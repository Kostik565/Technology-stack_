require "csv"

# Простір імен застосунку: помилки, модель, завантаження, збереження, аналіз, звіт.
module GradeBook
  HEADERS = %w[name subject grade].freeze

  class Error < StandardError; end
  class ReadError < Error; end
  class WriteError < Error; end
  class DataError < Error; end

  Record = Struct.new(:name, :subject, :grade)

  # ---------- Валідація ----------
  module Validator
    def self.text!(value, label)
      s = value.to_s.strip
      raise DataError, "#{label} не може бути порожнім" if s.empty?
      s
    end

    def self.grade!(value)
      grade = Integer(value.to_s.strip, 10) # "abc".to_i == 0, тому не to_i
      raise DataError, "Оцінка має бути від 0 до 100, отримано #{grade}" unless (0..100).cover?(grade)
      grade
    rescue ArgumentError, TypeError
      raise DataError, "Оцінка має бути цілим числом, отримано #{value.inspect}"
    end
  end

  # ---------- Читання / запис CSV ----------
  module Storage
    def self.load(path)
      text = File.read(path, encoding: "UTF-8")
      raise ReadError, "Файл порожній: #{path}" if text.strip.empty?

      table = CSV.parse(text, headers: true, strip: true)
      unless table.headers == HEADERS
        raise DataError, "Очікувані заголовки #{HEADERS.join(',')}, знайдено #{table.headers.compact.join(',')}"
      end

      table.each_with_index.map { |row, i| build_record(row, i + 2) }
    rescue Errno::ENOENT
      raise ReadError, "Файл не знайдено: #{path}"
    rescue Errno::EACCES
      raise ReadError, "Немає прав на читання: #{path}"
    rescue CSV::MalformedCSVError => e
      raise DataError, "Некоректний CSV: #{e.message}"
    end

    def self.save(path, records)
      csv = CSV.generate do |out|
        out << HEADERS
        records.each { |r| out << [r.name, r.subject, r.grade] }
      end
      File.write(path, csv, encoding: "UTF-8")
    rescue SystemCallError => e
      raise WriteError, "Не вдалося записати #{path}: #{e.message}"
    end

    def self.build_record(row, line)
      Record.new(
        Validator.text!(row["name"], "Ім'я"),
        Validator.text!(row["subject"], "Предмет"),
        Validator.grade!(row["grade"])
      )
    rescue DataError => e
      raise DataError, "Рядок #{line}: #{e.message}"
    end
    private_class_method :build_record
  end

  # ---------- Редагування колекції ----------
  class Book
    attr_reader :records

    def initialize(path)
      @path = path
      @records = Storage.load(path)
    end

    def add(name, subject, grade)
      record = Record.new(Validator.text!(name, "Ім'я"), Validator.text!(subject, "Предмет"), Validator.grade!(grade))
      raise DataError, "Оцінка для #{record.name} з #{record.subject} уже існує (використайте редагування)" if find(record.name, record.subject)
      @records << record
      persist
    end

    def update(name, subject, grade)
      record = find(name, subject) or raise DataError, "Запис не знайдено: #{name} / #{subject}"
      record.grade = Validator.grade!(grade)
      persist
    end

    def delete(name, subject)
      record = find(name, subject) or raise DataError, "Запис не знайдено: #{name} / #{subject}"
      @records.delete(record)
      persist
    end

    def find(name, subject)
      @records.find { |r| r.name.casecmp?(name.to_s.strip) && r.subject.casecmp?(subject.to_s.strip) }
    end

    private

    def persist = Storage.save(@path, @records)
  end

  # ---------- Аналітика (чисті функції) ----------
  module Analytics
    def self.mean(values) = values.sum.to_f / values.size

    def self.student_averages(records)
      records.group_by(&:name).transform_values { |rs| mean(rs.map(&:grade)) }
    end

    def self.subject_averages(records)
      records.group_by(&:subject).transform_values { |rs| mean(rs.map(&:grade)) }
    end

    # => [[name, avg], ...] з найвищим / найнижчим середнім (можливі нічиї)
    def self.best(records) = extremes(records, :max)
    def self.worst(records) = extremes(records, :min)

    def self.extremes(records, kind)
      avgs = student_averages(records)
      return [] if avgs.empty?
      target = avgs.values.public_send(kind)
      avgs.select { |_, v| v == target }.to_a
    end

    def self.search(records, query)
      q = query.to_s.strip.downcase
      records.select { |r| r.name.downcase.include?(q) }
    end
  end

  # ---------- Форматування та звіт ----------
  module Report
    def self.fmt(avg) = format("%.2f", avg)

    def self.list(records)
      return "Даних немає." if records.empty?
      records.map { |r| format("%-12s %-12s %3d", r.name, r.subject, r.grade) }.join("\n")
    end

    def self.pairs(pairs) = pairs.map { |name, avg| format("%-12s %s", name, fmt(avg)) }.join("\n")

    def self.render(records)
      return "Даних для звіту немає.\n" if records.empty?
      best = Analytics.best(records)
      worst = Analytics.worst(records)
      [
        "СТАТИСТИЧНИЙ ЗВІТ",
        "=" * 40,
        "Усього оцінок: #{records.size}",
        "",
        "Усі оцінки:", list(records), "",
        "Середній бал студентів:", pairs(Analytics.student_averages(records)), "",
        "Найвищий середній бал: #{best.map { |n, a| "#{n} (#{fmt(a)})" }.join(', ')}",
        "Найнижчий середній бал: #{worst.map { |n, a| "#{n} (#{fmt(a)})" }.join(', ')}", "",
        "Середній бал за предметами:", pairs(Analytics.subject_averages(records))
      ].join("\n") + "\n"
    end

    def self.save(path, text)
      File.write(path, text, encoding: "UTF-8")
    rescue SystemCallError => e
      raise WriteError, "Не вдалося записати звіт #{path}: #{e.message}"
    end
  end
end
