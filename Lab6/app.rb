require_relative "../Lab6/grade_book"

DATA_PATH   = ARGV.first || File.expand_path("../Lab6/grades.csv", __dir__)
REPORT_PATH = File.expand_path("../Lab6/report.txt", __dir__)

MENU = <<~TEXT

  === Аналіз успішності студентів ===
  1. Список усіх оцінок
  2. Середній бал кожного студента
  3. Найвищий та найнижчий середній бал
  4. Середній бал за предметами
  5. Пошук студента за іменем
  6. Зберегти звіт у report.txt
  7. Додати оцінку
  8. Змінити оцінку
  9. Видалити оцінку
  0. Вихід
TEXT

# Повертає введений рядок або nil, якщо stdin закрито (Ctrl+D)
def ask(prompt)
  print "#{prompt}: "
  $stdin.gets&.chomp
end

def handle(choice, book)
  records = book.records
  case choice
  when "1" then puts GradeBook::Report.list(records)
  when "2" then puts GradeBook::Report.pairs(GradeBook::Analytics.student_averages(records))
  when "3"
    puts "Найвищий:  #{GradeBook::Report.pairs(GradeBook::Analytics.best(records))}"
    puts "Найнижчий: #{GradeBook::Report.pairs(GradeBook::Analytics.worst(records))}"
  when "4" then puts GradeBook::Report.pairs(GradeBook::Analytics.subject_averages(records))
  when "5"
    found = GradeBook::Analytics.search(records, ask("Ім'я (або частина)"))
    puts found.empty? ? "Нікого не знайдено." : GradeBook::Report.list(found)
  when "6"
    GradeBook::Report.save(REPORT_PATH, GradeBook::Report.render(records))
    puts "Звіт збережено: #{REPORT_PATH}"
  when "7"
    book.add(ask("Ім'я"), ask("Предмет"), ask("Оцінка (0-100)"))
    puts "Додано."
  when "8"
    book.update(ask("Ім'я"), ask("Предмет"), ask("Нова оцінка (0-100)"))
    puts "Змінено."
  when "9"
    book.delete(ask("Ім'я"), ask("Предмет"))
    puts "Видалено."
  else puts "Невідомий пункт меню."
  end
end

begin
  book = GradeBook::Book.new(DATA_PATH)
rescue GradeBook::ReadError => e
  warn "Помилка читання: #{e.message}"; exit 3
rescue GradeBook::DataError => e
  warn "Помилка даних: #{e.message}"; exit 2
end

loop do
  puts MENU
  choice = ask("Ваш вибір")
  break if choice.nil? || choice.strip == "0"

  begin
    handle(choice.strip, book)
  rescue GradeBook::Error => e # помилка однієї дії не валить усю програму
    warn "Помилка: #{e.message}"
  end
end
puts "До побачення!"
