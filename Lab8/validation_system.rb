# validation_system.rb
# Універсальна система валідації даних користувачів.
# Правило = lambda, яка приймає значення і повертає nil (ок) або рядок з помилкою.

# --- Фабрика правил (уникаємо дублювання) ---------------------------------
# Замикання: повернута lambda "пам'ятає" message і check.
def build_rule(message, check)
  ->(value) { check.call(value) ? nil : message }
end

# --- 1. Базові правила (Lambda) -------------------------------------------
name_rule      = build_rule("Ім'я повинно містити від 3 до 30 символів",
                            ->(v) { v.is_a?(String) && v.length.between?(3, 30) })
age_rule       = build_rule("Вік повинен бути від 18 до 100",
                            ->(v) { v.is_a?(Integer) && v.between?(18, 100) })
email_rule     = build_rule("Некоректний email",
                            ->(v) { v.is_a?(String) && v.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/) })
digit_rule     = build_rule("Пароль повинен містити хоча б одну цифру",
                            ->(v) { v.is_a?(String) && v.match?(/\d/) })
uppercase_rule = build_rule("Пароль повинен містити хоча б одну велику літеру",
                            ->(v) { v.is_a?(String) && v.match?(/[[:upper:]]/) })
required_rule  = build_rule("Поле обов'язкове",
                            ->(v) { !v.nil? && !v.to_s.strip.empty? })

# --- 3. Власне правило через замикання (Closure) ---------------------------
def create_min_length_validator(length)
  build_rule("Мінімальна довжина: #{length} символів",
             ->(v) { v.is_a?(String) && v.length >= length })
end

# --- 2. Універсальний валідатор --------------------------------------------
# Перевіряє ВСІ правила (без зупинки на першій помилці), збирає повідомлення.
def validate(value, rules)
  rules.map { |rule| rule.call(value) }.compact
end

# --- 6. Умовна валідація (Proc) --------------------------------------------
# Повертає Proc, який за користувачем вирішує, які правила діють.
def conditional_rules(condition, rules)
  Proc.new { |user| condition.call(user) ? rules : [] }
end

under_21 = Proc.new { |user| user[:age].is_a?(Integer) && user[:age] < 21 }

# --- 4. Валідація користувача ----------------------------------------------
# Для поля можна передати масив правил або Proc, що обирає правила за користувачем.
def validate_user(user, validators)
  validators.to_h do |field, rules|
    active_rules = rules.respond_to?(:call) ? rules.call(user) : rules
    [field, validate(user[field], active_rules)]
  end
end

# --- 5. Обробка результатів (Block) ----------------------------------------
def process_users(users, &block)
  raise ArgumentError, "Потрібен блок" unless block_given?

  users.map(&block)
end

# --- Налаштування валідаторів ----------------------------------------------
validators = {
  name:         [name_rule],
  age:          [age_rule],
  email:        [email_rule],
  password:     [create_min_length_validator(8), digit_rule, uppercase_rule],
  parent_email: conditional_rules(under_21, [required_rule, email_rule])
}.freeze

# --- Демонстрація ----------------------------------------------------------
users = [
  { name: "Олена",  age: 25, email: "olena@example.com", password: "Secret123" },
  { name: "Al",     age: 17, email: "bad-email",         password: "short" },
  { name: "Максим", age: 19, email: "max@example.com",   password: "Password1",
    parent_email: "parent@example.com" },
  { name: "Іра",    age: 20, email: "ira@example.com",   password: "Qwerty123" }
].map(&:freeze).freeze

process_users(users) do |user|
  errors = validate_user(user, validators)
  status = errors.values.all?(&:empty?) ? "ВАЛІДНИЙ" : "Є ПОМИЛКИ"
  puts "\n#{user[:name]} (#{status})"
  errors.each do |field, messages|
    puts "  #{field}: #{messages.empty? ? 'OK' : messages.join('; ')}"
  end
end

puts "\nПриклад Hash: #{validate_user(users[1], validators)}"
puts "Оригінал не змінено: #{users[1]}"
