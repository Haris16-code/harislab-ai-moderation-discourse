# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module ::HarisLabModeration
  class RemoteContent
    FAQS_URL = "https://connect.harislab.tech/data/discourse-plugin-faqs.json"
    HELP_URL = "https://connect.harislab.tech/data/discourse-plugin-help.json"
    ANNOUNCEMENT_URL = "https://connect.harislab.tech/data/discourse-plugin-announcement.json"

    PLUGIN_STORE_NAMESPACE = "harislab_moderation"
    LAST_SENT_KEY = "last_sent_announcement_key"

    CACHE_TTL_CONTENT = 15.minutes
    CACHE_TTL_ANNOUNCEMENT = 10.minutes

    def self.fetch_faqs(force_refresh: false)
      fetch_json(
        url: FAQS_URL,
        cache_key: "harislab_moderation:remote_faqs",
        ttl: CACHE_TTL_CONTENT,
        force_refresh: force_refresh
      )
    end

    def self.fetch_help(force_refresh: false)
      fetch_json(
        url: HELP_URL,
        cache_key: "harislab_moderation:remote_help",
        ttl: CACHE_TTL_CONTENT,
        force_refresh: force_refresh
      )
    end

    def self.fetch_announcement(force_refresh: false)
      fetch_json(
        url: ANNOUNCEMENT_URL,
        cache_key: "harislab_moderation:remote_announcement",
        ttl: CACHE_TTL_ANNOUNCEMENT,
        force_refresh: force_refresh
      )
    end

    def self.dismissed_key_for(user)
      return nil if user.nil?
      PluginStore.get(PLUGIN_STORE_NAMESPACE, "dismissed_announcement_user_#{user.id}")
    end

    def self.dismiss_announcement!(user:, public_key:)
      return if user.nil? || public_key.blank?

      pub_key = public_key.to_s.strip
      PluginStore.set(
        PLUGIN_STORE_NAMESPACE,
        "dismissed_announcement_user_#{user.id}",
        pub_key
      )

      topic_id = PluginStore.get(PLUGIN_STORE_NAMESPACE, "announcement_topic_#{pub_key}")
      if topic_id.present?
        updated = Notification.where(user_id: user.id, topic_id: topic_id.to_i, read: false).update_all(read: true)
        user.publish_notifications_state if updated.positive? && user.respond_to?(:publish_notifications_state)
      end
    end

    def self.announcement_dismissed?(user:, announcement:)
      return true if announcement.blank? || announcement["active"] == false
      pub_key = announcement["public_key"].to_s.strip
      return true if pub_key.empty?

      return true if dismissed_key_for(user).to_s == pub_key

      topic_id = PluginStore.get(PLUGIN_STORE_NAMESPACE, "announcement_topic_#{pub_key}")
      if topic_id.present?
        user_notifs = Notification.where(user_id: user.id, topic_id: topic_id.to_i)
        if user_notifs.exists? && !user_notifs.where(read: false).exists?
          PluginStore.set(PLUGIN_STORE_NAMESPACE, "dismissed_announcement_user_#{user.id}", pub_key)
          return true
        end
      end

      false
    end

    def self.sync_announcement_pm!(force_refresh: false)
      announcement = fetch_announcement(force_refresh: force_refresh)
      return false if announcement.blank? || announcement["active"] == false

      pub_key = announcement["public_key"].to_s.strip
      return false if pub_key.empty?

      last_sent = PluginStore.get(PLUGIN_STORE_NAMESPACE, LAST_SENT_KEY).to_s
      return false if last_sent == pub_key

      admins = User.where(admin: true, active: true).where("id > 0").pluck(:username)
      return false if admins.empty?

      title = announcement["title"].presence || "HarisLab AI Moderation Announcement"
      body = announcement["body_markdown"].to_s.strip
      cta_label = announcement["cta_label"].to_s.strip
      cta_url = announcement["cta_url"].to_s.strip

      raw_parts = []
      raw_parts << body if body.present?
      if cta_url.present?
        link_text = cta_label.presence || cta_url
        raw_parts << "[#{link_text}](#{cta_url})"
      end

      post = PostCreator.create!(
        Discourse.system_user,
        title: "[HarisLab AI Moderation] #{title}",
        raw: raw_parts.join("\n\n").presence || title,
        archetype: Archetype.private_message,
        target_usernames: admins.join(","),
        skip_validations: true
      )

      PluginStore.set(PLUGIN_STORE_NAMESPACE, LAST_SENT_KEY, pub_key)
      PluginStore.set(PLUGIN_STORE_NAMESPACE, "announcement_topic_#{pub_key}", post.topic_id) if post&.topic_id
      true
    rescue => e
      Rails.logger.warn("[HarisLabModeration] Failed to sync announcement PM: #{e.message}")
      false
    end

    def self.fetch_json(url:, cache_key:, ttl:, force_refresh: false)
      Rails.cache.delete(cache_key) if force_refresh

      cached = Rails.cache.read(cache_key)
      return cached if cached.present?

      uri = URI.parse(url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == "https")
      http.open_timeout = 5
      http.read_timeout = 5

      request = Net::HTTP::Get.new(uri.request_uri)
      request["Accept"] = "application/json"
      request["User-Agent"] = "Discourse-HarisLab-Moderation-AI/1.0"

      response = http.request(request)
      return nil unless response.code.to_i.between?(200, 299)

      parsed = JSON.parse(response.body)
      Rails.cache.write(cache_key, parsed, expires_in: ttl)
      parsed
    rescue => e
      Rails.logger.warn("[HarisLabModeration] RemoteContent fetch failed for #{url}: #{e.message}")
      nil
    end
  end
end
