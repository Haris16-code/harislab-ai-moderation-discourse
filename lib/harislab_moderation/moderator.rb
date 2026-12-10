# frozen_string_literal: true

module ::HarisLabModeration
  class Moderator
    def initialize(client: Client.new)
      @client = client
    end

    def enabled?
      SiteSetting.harislab_moderation_enabled && @client.configured?
    end

    def exempt?(user:, category_id: nil)
      return true if user.nil? || user.id <= 0
      return true if SiteSetting.harislab_bypass_staff && user.staff?

      tl_threshold = SiteSetting.harislab_bypass_trust_level.to_s
      if tl_threshold != "never" && user.trust_level >= tl_threshold.to_i
        return true
      end

      exempt_group_ids = SiteSetting.harislab_exempt_groups.to_s.split("|").map(&:to_i).reject(&:zero?)
      if exempt_group_ids.any? && user.group_users.where(group_id: exempt_group_ids).exists?
        return true
      end

      if category_id.present?
        exempt_cat_ids = SiteSetting.harislab_exempt_categories.to_s.split("|").map(&:to_i).reject(&:zero?)
        return true if exempt_cat_ids.include?(category_id.to_i)
      end

      false
    end

    def check_content(raw:, title: nil, uploads: [])
      text = [title, raw].compact.map(&:to_s).map(&:strip).reject(&:empty?).join("\n\n")

      if text.present?
        text_result = @client.moderate_text(text)
        if ReasonFormatter.should_flag?(text_result)
          return build_flagged_outcome(text_result)
        end
      end

      if SiteSetting.harislab_moderate_images && uploads.present?
        image_outcome = check_uploads(uploads, caption: text.presence)
        return image_outcome if image_outcome[:flagged]
      end

      { flagged: false }
    end

    def check_upload_file(file_path:, filename:, content_type:, text: nil)
      result = @client.moderate_upload(
        file_path: file_path,
        filename: filename,
        content_type: content_type,
        text: text,
        translate: SiteSetting.harislab_translate_non_english
      )

      if ReasonFormatter.should_flag?(result)
        build_flagged_outcome(result)
      else
        { flagged: false, result: result }
      end
    end

    def apply_post_action!(post:, outcome:, event_type: "post_created")
      return if post.nil? || !outcome[:flagged]

      reason_output = outcome[:reason_output]
      result = outcome[:result] || {}
      mode = SiteSetting.harislab_moderation_mode

      if mode == "hold_and_flag" && !post.hidden?
        post.hide!(
          PostActionType.types[:inappropriate],
          Post.hidden_reasons[:flag_threshold_reached]
        )
      end

      create_reviewable!(post: post, outcome: outcome, event_type: event_type)
      notify_user!(post: post, user_message: outcome[:user_message])
    end

    private

    def check_uploads(uploads, caption: nil)
      remote_items = []

      uploads.each do |upload|
        next if upload.nil?
        next unless supported_upload?(upload)

        local_path = Discourse.store.path_for(upload)
        if local_path.present? && File.exist?(local_path)
          res = @client.moderate_upload(
            file_path: local_path,
            filename: upload.original_filename,
            text: caption,
            translate: SiteSetting.harislab_translate_non_english
          )
          return build_flagged_outcome(res) if ReasonFormatter.should_flag?(res)
        elsif upload.url.present?
          full_url = Discourse.store.cdn_url(upload.url)
          full_url = "#{Discourse.base_url}#{full_url}" if full_url.start_with?("/")
          remote_items << { text: caption.to_s, image_url: full_url }
        end
      end

      if remote_items.any?
        batch_results = @client.moderate_batch(remote_items)
        batch_results.each do |res|
          return build_flagged_outcome(res) if ReasonFormatter.should_flag?(res)
        end
      end

      { flagged: false }
    end

    def supported_upload?(upload)
      ext = ".#{upload.extension.to_s.downcase}"
      Client::SUPPORTED_IMAGE_TYPES.key?(ext) && upload.filesize.to_i <= Client::MAX_IMAGE_BYTES
    end

    def build_flagged_outcome(result)
      reason_output = ReasonFormatter.format_reason(result)
      {
        flagged: true,
        result: result,
        reason_output: reason_output,
        user_message: ReasonFormatter.format_user_message(reason_output)
      }
    end

    def create_reviewable!(post:, outcome:, event_type:)
      result = outcome[:result] || {}
      reviewable = ::ReviewableHarislabModeration.needs_review!(
        created_by: Discourse.system_user,
        target: post,
        target_created_by: post.user,
        topic: post.topic,
        reviewable_by_moderator: true,
        payload: {
          reason_output: outcome[:reason_output],
          verdict: result[:verdict],
          categories: ReasonFormatter.enabled_flagged_categories(result),
          detected_language: result[:detected_language],
          translated_text: result[:translated_text],
          event_type: event_type,
          content_type: (post.is_first_post? ? "Post" : "Reply"),
          post_raw: post.raw
        }
      )

      reviewable.add_score(
        Discourse.system_user,
        PostActionType.types[:inappropriate],
        reason: I18n.t("harislab_moderation.flag_reason", reason: outcome[:reason_output]),
        force_review: true
      )

      reviewable
    end

    def notify_user!(post:, user_message:)
      return if post.user.nil? || post.user.id <= 0

      PostCreator.create!(
        Discourse.system_user,
        title: I18n.t("harislab_moderation.held_pm_title"),
        raw: I18n.t(
          "harislab_moderation.held_pm_body",
          username: post.user.username,
          message: user_message
        ),
        archetype: Archetype.private_message,
        target_usernames: post.user.username,
        skip_validations: true
      )
    rescue StandardError => e
      Rails.logger.warn("[HarisLabModeration] Failed to send user notice: #{e.message}")
    end
  end
end
