# event_bus.rb
# Система обробки подій: підписки, фільтри, middleware, помилки, статистика.

Subscription = Struct.new(:id, :handler)

class EventBus
  include Enumerable # перебирає журнал подій; на ньому побудована статистика

  STAT_KEYS = %i[published handled errors rejected].freeze

  def initialize
    @subscriptions  = Hash.new { |hash, event| hash[event] = [] }
    @filters        = Hash.new { |hash, event| hash[event] = [] }
    @middlewares    = []
    @error_handlers = []
    @log            = []
    @last_id        = 0
  end

  # --- 1. Підписка (Block) ---------------------------------------------------
  def subscribe(event, &block)
    raise ArgumentError, "Потрібен блок-обробник" unless block

    id = (@last_id += 1)
    @subscriptions[event] << Subscription.new(id, block)
    id
  end

  def unsubscribe(event, id)
    removed = @subscriptions[event].reject! { |sub| sub.id == id }
    !removed.nil?
  end

  # --- 2. Middleware (Proc / Lambda) -----------------------------------------
  def use(middleware)
    @middlewares << middleware
    self
  end

  # --- 3. Фільтри (Lambda) ---------------------------------------------------
  def add_filter(event, predicate)
    @filters[event] << predicate
    self
  end

  # --- 4. Обробка помилок (Block) --------------------------------------------
  def on_error(&block)
    raise ArgumentError, "Потрібен блок-обробник" unless block

    @error_handlers << block
    self
  end

  # --- Публікація ------------------------------------------------------------
  def publish(event, payload = nil)
    unless passes_filters?(event, payload)
      @log << :rejected
      return false
    end

    dispatched = false # замикання: final змінює цю змінну
    final = lambda do |data|
      dispatched = true
      dispatch(event, data)
    end

    finished = guarded(event) { build_chain(final).call(payload) }

    if dispatched
      @log << :published
    elsif finished
      @log << :rejected # middleware зупинив обробку
    end
    dispatched
  end

  # --- 6. Статистика (Enumerable) --------------------------------------------
  def each(&block)
    return enum_for(:each) unless block

    @log.each(&block)
    self
  end

  def stats
    counts = tally
    STAT_KEYS.to_h { |key| [key, counts.fetch(key, 0)] }
  end

  private

  def passes_filters?(event, payload)
    @filters[event].all? { |predicate| predicate.call(payload) }
  end

  # Ланцюжок middleware: перший зареєстрований виконується першим.
  def build_chain(final)
    @middlewares.reverse.reduce(final) do |next_handler, middleware|
      ->(data) { middleware.call(data, next_handler) }
    end
  end

  def dispatch(event, data)
    @subscriptions[event].dup.each do |sub|
      @log << :handled if guarded(event, sub.id) { sub.handler.call(data) }
    end
  end

  # Єдине місце перехоплення помилок: повертає true, якщо блок виконано без помилки.
  def guarded(event, subscriber_id = nil)
    yield
    true
  rescue StandardError => e
    report_error(event, e, subscriber_id)
    false
  end

  def report_error(event, error, subscriber_id)
    @log << :errors
    @error_handlers.each do |handler|
      handler.call(event, error, subscriber_id)
    rescue StandardError
      nil # збій самого обробника помилок не зупиняє шину
    end
  end
end

# --- 5. Замикання: rate limiter ---------------------------------------------
def create_rate_limiter(limit)
  count = 0 # внутрішній лічильник, живе між викликами lambda
  lambda do |_payload|
    return false if count >= limit

    count += 1
    true
  end
end

# --- Демонстрація -----------------------------------------------------------
bus = EventBus.new

bus.on_error do |event, error, subscriber_id|
  puts "  [ПОМИЛКА] подія #{event}, підписник #{subscriber_id.inspect}: #{error.message}"
end

# Фабрика middleware (замикання над name)
tracer  = ->(name) { ->(payload, next_handler) { puts "  [mw:#{name}] #{payload}"; next_handler.call(payload) } }
enrich  = Proc.new { |payload, next_handler| next_handler.call(payload.merge(processed: true)) }
blocker = ->(payload, next_handler) { payload[:spam] ? nil : next_handler.call(payload) }

bus.use(tracer.call("перший")).use(enrich).use(tracer.call("другий")).use(blocker)

bus.add_filter(:order_created, ->(payload) { payload[:amount].to_i.positive? })
bus.add_filter(:order_created, create_rate_limiter(3))

first_id = bus.subscribe(:order_created) { |p| puts "  Підписник 1: замовлення ##{p[:id]}" }
bus.subscribe(:order_created) { |_p| raise "Збій підписника 2" }
bus.subscribe(:order_created) { |p| puts "  Підписник 3: сума #{p[:amount]}" }

[
  { id: 1, amount: 100 },
  { id: 2, amount: 0 },
  { id: 3, amount: 50, spam: true },
  { id: 4, amount: 70 },
  { id: 5, amount: 10 }
].each do |order|
  puts "\nПублікація #{order}"
  puts "  результат: #{bus.publish(:order_created, order.freeze)}"
end

puts "\n--- unsubscribe ---"
puts "Видалено підписника #{first_id}: #{bus.unsubscribe(:order_created, first_id)}"
puts "Повторне видалення: #{bus.unsubscribe(:order_created, first_id)}"

puts "\nСтатистика: #{bus.stats}"
