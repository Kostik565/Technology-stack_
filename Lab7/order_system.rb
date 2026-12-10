# order_system.rb

# --- Модель даних (незмінна) ---------------------------------------------
Order = Struct.new(:id, :customer, :amount, :status, :category, keyword_init: true) do
  def initialize(*)
    super
    freeze                      # початкові дані не можна змінити
  end

  def paid?
    status == :paid
  end

  # Повертає НОВУ копію з оновленими полями (оригінал не змінюється)
  def with(**changes)
    Order.new(**to_h, **changes)
  end
end

# --- 1. Фільтрація (Block) ------------------------------------------------
def filter_orders(orders, &condition)
  orders.select(&condition)
end

# --- 2. Система знижок (Lambda) -------------------------------------------
# Фабрика правил: уникаємо дублювання логіки «умова -> ставка знижки»
build_rule = ->(rate, predicate) { ->(order) { predicate.call(order) ? rate : 0.0 } }

over_1000_discount   = build_rule.call(0.10, ->(o) { o.amount > 1000 })
books_discount       = build_rule.call(0.05, ->(o) { o.category == :books })
electronics_discount = build_rule.call(0.15, ->(o) { o.category == :electronics })

def apply_discount(order, rule)
  rate = rule.call(order)                       # lambda повертає ставку
  order.with(amount: (order.amount * (1 - rate)).round(2))
end

# --- 3. Обробка замовлень (Proc) ------------------------------------------
def process_orders(orders, operation)
  orders.map { |order| operation.call(order) }
end

# --- 4. Статистика (map, select, reduce) ----------------------------------
def calculate_statistics(orders)
  paid         = orders.select(&:paid?)
  total_amount = paid.map(&:amount).reduce(0) { |sum, amount| sum + amount }
  average      = paid.empty? ? 0 : (total_amount / paid.size).round(2)

  {
    total_orders: orders.size,
    paid_orders:  paid.size,
    total_amount: total_amount.round(2),
    average_amount: average
  }
end

# --- Демонстрація ---------------------------------------------------------
orders = [
  Order.new(id: 1, customer: "Олена",  amount: 1500, status: :paid,      category: :electronics),
  Order.new(id: 2, customer: "Ігор",   amount: 200,  status: :paid,      category: :books),
  Order.new(id: 3, customer: "Марія",  amount: 800,  status: :pending,   category: :clothing),
  Order.new(id: 4, customer: "Андрій", amount: 1200, status: :cancelled, category: :clothing),
  Order.new(id: 5, customer: "Софія",  amount: 300,  status: :paid,      category: :electronics)
].freeze

puts "== Фільтрація: оплачені замовлення електроніки =="
filtered = filter_orders(orders) { |o| o.paid? && o.category == :electronics }
filtered.each { |o| puts o.to_h }

puts "\n== Знижки =="
[over_1000_discount, books_discount, electronics_discount].each_with_index do |rule, i|
  discounted = orders.map { |o| apply_discount(o, rule) }
  puts "Правило #{i + 1}: #{discounted.map(&:amount)}"
end

puts "\n== Обробка (Proc): опис замовлень =="
describe = Proc.new { |o| "##{o.id} #{o.customer}: #{o.amount} грн (#{o.status}, #{o.category})" }
puts process_orders(orders, describe)

puts "\n== Статистика =="
calculate_statistics(orders).each { |key, value| puts "#{key}: #{value}" }

puts "\nОригінал не змінено: #{orders.first.amount}"