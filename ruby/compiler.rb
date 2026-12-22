# frozen_string_literal: true

module Payroll
  # 構文木を命令列にする。命令は[命令番号, 引数]の2要素で並べる
  class Compiler
    attr_reader :code, :starts

    def initialize(roots)
      @code = [0]
      @code.clear
      @starts = [0]
      roots.each do |root|
        emit(root)
        @starts << @code.size
      end
    end

    private

    def put(operation, argument)
      @code << operation << argument
    end

    def emit(node)
      case node.kind
      when :const then put(0, node.value)
      when :var then put(1, node.value)
      when :lookup then emit_lookup(node)
      when :if then emit_if(node)
      else emit_binary(node)
      end
    end

    def emit_lookup(node)
      emit(node.first)
      put(11, node.value)
    end

    def emit_if(node)
      emit(node.first)
      put(9, 0)
      to_else = @code.size - 1
      emit(node.second)
      put(10, 0)
      to_end = @code.size - 1
      @code[to_else] = @code.size
      emit(node.third)
      @code[to_end] = @code.size
    end

    def emit_binary(node)
      emit(node.first)
      emit(node.second)
      put(binary_code(node.kind), 0)
    end

    def binary_code(kind)
      case kind
      when :add then 2
      when :sub then 3
      when :mul then 4
      when :div then 5
      when :gt then 6
      when :min then 7
      else 8
      end
    end
  end
end
