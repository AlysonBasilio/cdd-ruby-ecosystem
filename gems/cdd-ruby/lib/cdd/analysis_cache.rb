require "fileutils"
require "tempfile"

module CDD
  class AnalysisCache
    SCHEMA = 1
    MAX_ENTRY_BYTES = 64 * 1024 * 1024

    def initialize(directory)
      @directory = File.expand_path(directory)
    end

    def fetch(key)
      path = File.join(@directory, "#{key}.json")
      stored = read(path, key)
      return [stored, []] if stored

      units, diagnostics = yield
      write(path, key, units) if diagnostics.empty?
      [units, diagnostics]
    end

    private

    def read(path, key)
      stat = File.lstat(path)
      return unless stat.file? && stat.size <= MAX_ENTRY_BYTES

      record = JSON.parse(File.binread(path), symbolize_names: true)
      return unless record.fetch(:schema) == SCHEMA && record.fetch(:key) == key

      record.fetch(:units).map do |entry|
        %i[findings references].each do |name|
          entry[name] = entry.fetch(name).map { |item| Finding.new(**item) }.freeze
        end
        Unit.new(**entry)
      end
    rescue JSON::ParserError, KeyError, ArgumentError, TypeError, NoMethodError, SystemCallError
      nil
    end

    def write(path, key, units)
      data = JSON.generate(schema: SCHEMA, key: key, units: units.map do |unit|
        Unit.members.to_h do |name|
          value = unit.public_send(name)
          value = value.map(&:to_h) if %i[findings references].include?(name)
          [name, value]
        end
      end)
      return if data.bytesize > MAX_ENTRY_BYTES

      FileUtils.mkdir_p(@directory, mode: 0o700)
      Tempfile.create("cdd-", @directory) do |temporary|
        temporary.binmode
        temporary.write(data)
        temporary.close
        File.rename(temporary.path, path)
      end
    rescue SystemCallError
      # A read-only or unavailable cache must not prevent analysis.
      nil
    end
  end
end
