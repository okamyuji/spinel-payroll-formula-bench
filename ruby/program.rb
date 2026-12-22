# frozen_string_literal: true

module Payroll
  # 計算式の構文木の節
  class Node
    attr_reader :kind, :value, :name, :first, :second, :third

    def initialize(kind, value, name = '')
      @kind = kind
      @value = value
      @name = name
      @first = nil
      @second = nil
      @third = nil
    end

    def attach(first, second = nil, third = nil)
      @first = first
      @second = second
      @third = third
      self
    end
  end

  # キー以下で最大の行を引く等級表
  class Table
    def initialize(keys, values)
      @keys = keys
      @values = values
    end

    def lookup(key)
      found = count_up_to(key, @keys.size)
      found.zero? ? 0 : @values[found - 1]
    end

    private

    def count_up_to(key, high)
      low = 0
      while low < high
        middle = (low + high) / 2
        if @keys[middle] <= key
          low = middle + 1
        else
          high = middle
        end
      end
      low
    end
  end

  # slotsは列、month、規則の順に番号を振る
  class Program
    attr_reader :columns, :slots, :rule_names, :roots, :tables, :outputs

    def initialize(columns)
      @columns = columns
      @slots = {}
      (columns + ['month']).each { |name| @slots[name] = @slots.size }
      @rule_names = []
      @roots = []
      @tables = []
      @outputs = []
    end

    def add_rule(name, root)
      @slots[name] = @slots.size
      @rule_names << name
      @roots << root
    end
  end
end
