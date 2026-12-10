# frozen_string_literal: true

class ReviewableHarislabModerationSerializer < ReviewableSerializer
  target_attributes :raw, :cooked, :post_number

  payload_attributes(
    :reason_output,
    :verdict,
    :categories,
    :detected_language,
    :translated_text,
    :event_type,
    :content_type,
    :post_raw
  )
end
