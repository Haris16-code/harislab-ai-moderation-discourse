# frozen_string_literal: true

require "rails_helper"

RSpec.describe HarisLabModeration::ReasonFormatter do
  before do
    SiteSetting.harislab_flag_sexual = true
    SiteSetting.harislab_flag_violence = true
    SiteSetting.harislab_flag_harassment = true
    SiteSetting.harislab_flag_self_harm = true
    SiteSetting.harislab_flag_weapons_drugs = true
    SiteSetting.harislab_flag_threat_illegal = true
  end

  it "formats reason_output with verdict, categories, and detected_language" do
    result = {
      flagged: true,
      verdict: "UNSAFE | HATE_HARASSMENT",
      detected_language: "es",
      categories: {
        "sexual" => false,
        "harassment" => true
      }
    }

    expect(described_class.should_flag?(result)).to eq(true)
    expect(described_class.format_reason(result)).to eq(
      "UNSAFE | HATE_HARASSMENT (Categories: harassment; Language: es)"
    )
  end

  it "respects disabled category toggles including hyphenated self-harm" do
    SiteSetting.harislab_flag_self_harm = false
    result = {
      flagged: true,
      verdict: "UNSAFE | SELF_HARM",
      categories: { "self-harm" => true }
    }

    expect(described_class.should_flag?(result)).to eq(false)
  end

  it "substitutes {reason_output} into user-facing message" do
    SiteSetting.harislab_blocked_user_message = "Blocked due to: {reason_output}"
    expect(described_class.format_user_message("UNSAFE | NSFW")).to eq("Blocked due to: UNSAFE | NSFW")
  end
end
