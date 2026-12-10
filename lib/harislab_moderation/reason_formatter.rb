# frozen_string_literal: true

module ::HarisLabModeration
  class ReasonFormatter
    CATEGORY_SETTING_MAP = {
      "sexual" => :harislab_flag_sexual,
      "violence" => :harislab_flag_violence,
      "harassment" => :harislab_flag_harassment,
      "self-harm" => :harislab_flag_self_harm,
      "weapons_drugs" => :harislab_flag_weapons_drugs,
      "threat_illegal" => :harislab_flag_threat_illegal
    }.freeze

    VERDICT_LABELS = {
      "SAFE" => "Safe",
      "UNSAFE" => "Unsafe Content",
      "UNSAFE | NSFW" => "Adult | NSFW Content",
      "UNSAFE | VIOLENCE_GORE" => "Violence | Gore",
      "UNSAFE | WEAPONS_DRUGS" => "Weapons | Drugs",
      "UNSAFE | HATE_HARASSMENT" => "Hate Speech | Harassment",
      "UNSAFE | SELF_HARM" => "Self-Harm",
      "UNSAFE | THREAT_ILLEGAL" => "Threats | Illegal Activity"
    }.freeze

    CATEGORY_LABELS = {
      "sexual" => "Adult / NSFW",
      "violence" => "Violence",
      "harassment" => "Harassment",
      "hate" => "Hate Speech",
      "self-harm" => "Self-Harm",
      "weapons_drugs" => "Weapons & Drugs",
      "threat_illegal" => "Threats & Illegal"
    }.freeze

    def self.humanize_verdict(verdict)
      key = verdict.to_s.strip
      VERDICT_LABELS[key] || key.sub(/\AUNSAFE\s*\|\s*/, "").tr("_", " ").split.map(&:capitalize).join(" ").presence || "Unsafe Content"
    end

    def self.humanize_category(category)
      key = category.to_s.strip
      CATEGORY_LABELS[key] || key.tr("_-", " ").split.map(&:capitalize).join(" ")
    end

    def self.enabled_flagged_categories(result)
      categories = result[:categories] || {}
      categories.each_with_object([]) do |(key, is_flagged), acc|
        next unless is_flagged == true

        setting_name = CATEGORY_SETTING_MAP[key.to_s]
        if setting_name.nil? || SiteSetting.public_send(setting_name)
          acc << key.to_s
        end
      end
    end

    def self.should_flag?(result)
      return false unless result && result[:flagged]

      categories = result[:categories] || {}
      return true if categories.empty?

      enabled_flagged_categories(result).any? ||
        (categories.values.none? { |v| v == true } && result[:verdict].to_s != "SAFE")
    end

    def self.format_reason(result)
      verdict_label = humanize_verdict(result[:verdict].presence || "UNSAFE")
      triggered = enabled_flagged_categories(result).map { |c| humanize_category(c) }

      return verdict_label if triggered.empty?

      "#{verdict_label} (#{triggered.join(', ')})"
    end

    def self.format_user_message(reason_output)
      template = SiteSetting.harislab_blocked_user_message.presence ||
        "Your content was blocked by automated moderation: {reason_output}."
      template.gsub("{reason_output}", reason_output.to_s)
    end
  end
end
