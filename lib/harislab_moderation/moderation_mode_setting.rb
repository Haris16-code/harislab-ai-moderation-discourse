# frozen_string_literal: true

module ::HarisLabModeration
  class ModerationModeSetting < ::EnumSiteSetting
    MODES = [
      { name: "Hold And Flag", value: "hold_and_flag" },
      { name: "Block Immediately", value: "block_immediately" },
      { name: "Flag Only", value: "flag_only" }
    ].freeze

    def self.valid_value?(val)
      MODES.any? { |m| m[:value] == val.to_s }
    end

    def self.values
      MODES
    end

    def self.translate_names?
      false
    end
  end
end
