module CDD
  module Signatures
    module_function

    def parse(source, path)
      require "rbs"
      buffer = RBS::Buffer.new(name: path, content: source.dup.force_encoding(Encoding::UTF_8))
      raise Error, "RBS source must be UTF-8" unless buffer.content.valid_encoding?

      _, _, declarations = RBS::Parser.parse_signature(buffer)
      [names(declarations, []).uniq.sort, []]
    rescue RBS::ParsingError => e
      [[], [{ file: path, line: e.location.start_line, column: e.location.start_column + 1, message: e.message }]]
    rescue Error => e
      [[], [{ file: path, message: e.message }]]
    end

    def names(declarations, prefix)
      declarations.flat_map do |declaration|
        next [] unless declaration.is_a?(RBS::AST::Declarations::Class) || declaration.is_a?(RBS::AST::Declarations::Module)

        path = declaration.name.to_s
        segments = path.start_with?("::") ? path.delete_prefix("::").split("::") : prefix + path.split("::")
        [segments.join("::"), *names(declaration.members, segments)]
      end
    end
  end
end
