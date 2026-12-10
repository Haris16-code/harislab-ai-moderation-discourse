# frozen_string_literal: true

module ::Jobs
  class ModeratePost < ::Jobs::Base
    sidekiq_options queue: "critical"

    def execute(args)
      post = Post.find_by(id: args[:post_id])
      return if post.nil? || post.trashed?

      moderator = ::HarisLabModeration::Moderator.new
      return unless moderator.enabled?
      return if moderator.exempt?(user: post.user, category_id: post.topic&.category_id)

      title = post.is_first_post? ? post.topic&.title : nil
      outcome = moderator.check_content(
        raw: post.raw,
        title: title,
        uploads: post.uploads.to_a
      )

      if outcome[:flagged]
        moderator.apply_post_action!(
          post: post,
          outcome: outcome,
          event_type: args[:event_type] || "post_created"
        )
      end
    rescue ::HarisLabModeration::Client::RateLimitError => e
      attempt = args[:attempt].to_i + 1
      if attempt <= 3
        Jobs.enqueue_in(
          [e.retry_after_seconds, 5].max,
          :moderate_post,
          args.merge(attempt: attempt)
        )
      else
        Rails.logger.warn("[HarisLabModeration] Rate limit retries exhausted for post #{args[:post_id]}: #{e.message}")
      end
    rescue ::HarisLabModeration::Client::ApiError => e
      Rails.logger.warn("[HarisLabModeration] Async moderation failed for post #{args[:post_id]}: #{e.message}")
    end
  end
end
