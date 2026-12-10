# frozen_string_literal: true

# name: discourse-harislab-moderation-ai
# about: Real-time AI-powered comment, post, and image moderation across 100+ languages.
# version: 1.0.0
# authors: HarisLab
# url: https://github.com/Haris16-code/harislab-ai-moderation-discourse
# required_version: 3.1.0

require_relative "lib/harislab_moderation/moderation_mode_setting"

def self.humanized_name
  "HarisLab AI Moderation"
end

def self.discourse_owned?
  false
end

enabled_site_setting :harislab_moderation_enabled

register_asset "stylesheets/harislab-moderation.scss"

add_admin_route "harislab_moderation.title", "harislab-moderation"

after_initialize do
  require_relative "lib/harislab_moderation/client"
  require_relative "lib/harislab_moderation/reason_formatter"
  require_relative "lib/harislab_moderation/moderator"
  require_relative "lib/harislab_moderation/remote_content"
  require_relative "app/models/reviewable_harislab_moderation"
  require_relative "app/serializers/reviewable_harislab_moderation_serializer"
  require_relative "app/jobs/regular/moderate_post_job"
  require_relative "app/jobs/scheduled/harislab_announcement_sync"
  require_relative "app/controllers/harislab_moderation/admin_controller"

  ::HarislabModeration = ::HarisLabModeration unless defined?(::HarislabModeration)

  unless defined?(::HarisLabModeration::LabelFormatterPatch)
    module ::HarisLabModeration::LabelFormatterPatch
      def humanized_name(setting, *args, **kwargs)
        return super unless setting.to_s.start_with?("harislab_")

        setting
          .to_s
          .split("_")
          .map do |word|
            case word.downcase
            when "harislab"
              "HarisLab"
            when "api"
              "API"
            when "url"
              "URL"
            else
              word.capitalize
            end
          end
          .join(" ")
      end
    end

    SiteSettings::LabelFormatter.singleton_class.prepend(::HarisLabModeration::LabelFormatterPatch)
  end

  register_reviewable_type ReviewableHarislabModeration

  Discourse::Application.routes.append do
    get "/admin/plugins/harislab-moderation" => "admin/plugins#index",
        constraints: StaffConstraint.new
    get "/admin/plugins/harislab-moderation/usage" => "harislab_moderation/admin#usage",
        constraints: StaffConstraint.new
    get "/admin/plugins/harislab-moderation/resources" => "harislab_moderation/admin#resources",
        constraints: StaffConstraint.new
    post "/admin/plugins/harislab-moderation/dismiss-announcement" => "harislab_moderation/admin#dismiss_announcement",
         constraints: StaffConstraint.new
    post "/admin/plugins/harislab-moderation/test" => "harislab_moderation/admin#test",
         constraints: StaffConstraint.new
  end

  # 1. Real-time blocking on new posts & comments when mode == block_immediately
  NewPostManager.add_handler(10) do |manager|
    next nil unless SiteSetting.harislab_moderation_enabled
    next nil unless SiteSetting.harislab_moderation_mode == "block_immediately"

    moderator = ::HarisLabModeration::Moderator.new
    next nil unless moderator.enabled?
    next nil if moderator.exempt?(user: manager.user, category_id: manager.args[:category])

    begin
      outcome = moderator.check_content(
        raw: manager.args[:raw],
        title: manager.args[:title]
      )

      if outcome[:flagged]
        result = NewPostResult.new(:created_post, false)
        result.errors.add(:base, outcome[:user_message])
        result
      end
    rescue ::HarisLabModeration::Client::ApiError => e
      if SiteSetting.harislab_fail_open
        Rails.logger.warn("[HarisLabModeration] Fail-open on NewPostManager: #{e.message}")
        nil
      else
        result = NewPostResult.new(:created_post, false)
        result.errors.add(:base, "Moderation service unavailable. Please try again.")
        result
      end
    end
  end

  # 2. Real-time moderation on created posts & comments (hold_and_flag / flag_only)
  on(:post_created) do |post, _opts, user|
    next unless SiteSetting.harislab_moderation_enabled
    next if SiteSetting.harislab_moderation_mode == "block_immediately"

    moderator = ::HarisLabModeration::Moderator.new
    next unless moderator.enabled?
    next if moderator.exempt?(user: user || post.user, category_id: post.topic&.category_id)

    begin
      title = post.is_first_post? ? post.topic&.title : nil
      outcome = moderator.check_content(
        raw: post.raw,
        title: title,
        uploads: post.uploads.to_a
      )
      if outcome[:flagged]
        moderator.apply_post_action!(post: post, outcome: outcome, event_type: "post_created")
      end
    rescue ::HarisLabModeration::Client::RateLimitError => e
      Jobs.enqueue_in(
        [e.retry_after_seconds, 5].max,
        :moderate_post,
        post_id: post.id,
        event_type: "post_created"
      )
    rescue ::HarisLabModeration::Client::ApiError => e
      Rails.logger.warn("[HarisLabModeration] post_created check failed for post #{post.id}: #{e.message}")
      if SiteSetting.harislab_fail_open
        Jobs.enqueue_in(30, :moderate_post, post_id: post.id, event_type: "post_created")
      end
    end
  end

  # 3. Real-time blocking on post/comment edits when mode == block_immediately
  reloadable_patch do
    Post.class_eval do
      validate :harislab_validate_post_edit

      def harislab_validate_post_edit
        return unless SiteSetting.harislab_moderation_enabled
        return unless SiteSetting.harislab_moderate_edits
        return unless SiteSetting.harislab_moderation_mode == "block_immediately"
        return if new_record?
        return unless raw_changed?

        moderator = ::HarisLabModeration::Moderator.new
        return unless moderator.enabled?
        return if moderator.exempt?(user: acting_user || user, category_id: topic&.category_id)

        begin
          title = is_first_post? ? topic&.title : nil
          outcome = moderator.check_content(raw: raw, title: title)
          errors.add(:base, outcome[:user_message]) if outcome[:flagged]
        rescue ::HarisLabModeration::Client::ApiError => e
          unless SiteSetting.harislab_fail_open
            errors.add(:base, "Moderation service unavailable: #{e.message}")
          end
        end
      end
    end
  end

  # 4. Real-time moderation on post/comment edits (hold_and_flag / flag_only)
  on(:post_edited) do |post, _topic_changed, _revisor|
    next unless SiteSetting.harislab_moderation_enabled
    next unless SiteSetting.harislab_moderate_edits
    next if SiteSetting.harislab_moderation_mode == "block_immediately"

    moderator = ::HarisLabModeration::Moderator.new
    next unless moderator.enabled?
    next if moderator.exempt?(user: post.acting_user || post.user, category_id: post.topic&.category_id)

    begin
      title = post.is_first_post? ? post.topic&.title : nil
      outcome = moderator.check_content(
        raw: post.raw,
        title: title,
        uploads: post.uploads.to_a
      )
      if outcome[:flagged]
        moderator.apply_post_action!(post: post, outcome: outcome, event_type: "post_edited")
      end
    rescue ::HarisLabModeration::Client::RateLimitError => e
      Jobs.enqueue_in(
        [e.retry_after_seconds, 5].max,
        :moderate_post,
        post_id: post.id,
        event_type: "post_edited"
      )
    rescue ::HarisLabModeration::Client::ApiError => e
      Rails.logger.warn("[HarisLabModeration] post_edited check failed for post #{post.id}: #{e.message}")
      if SiteSetting.harislab_fail_open
        Jobs.enqueue_in(30, :moderate_post, post_id: post.id, event_type: "post_edited")
      end
    end
  end

  # 5. Direct image upload scanning in block_immediately mode
  on(:before_upload_creation) do |file, _is_image, upload, _validate_only|
    next unless SiteSetting.harislab_moderation_enabled
    next unless SiteSetting.harislab_moderate_images
    next unless SiteSetting.harislab_moderation_mode == "block_immediately"
    next if file.nil? || upload.nil?

    user = User.find_by(id: upload.user_id)
    moderator = ::HarisLabModeration::Moderator.new
    next unless moderator.enabled?
    next if moderator.exempt?(user: user)

    ext = File.extname(upload.original_filename.to_s).downcase
    next unless ::HarisLabModeration::Client::SUPPORTED_IMAGE_TYPES.key?(ext)
    next if File.size(file.path) > ::HarisLabModeration::Client::MAX_IMAGE_BYTES

    begin
      outcome = moderator.check_upload_file(
        file_path: file.path,
        filename: upload.original_filename,
        content_type: ::HarisLabModeration::Client::SUPPORTED_IMAGE_TYPES[ext]
      )
      if outcome[:flagged]
        upload.errors.add(:base, outcome[:user_message])
      end
    rescue ::HarisLabModeration::Client::ApiError => e
      unless SiteSetting.harislab_fail_open
        upload.errors.add(:base, "Image moderation unavailable: #{e.message}")
      end
    end
  end
end
