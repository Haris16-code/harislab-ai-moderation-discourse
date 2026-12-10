# frozen_string_literal: true

module ::HarisLabModeration
  class AdminController < ::Admin::AdminController
    requires_plugin "discourse-harislab-moderation-ai"

    def usage
      client = Client.new
      unless client.configured?
        return render_json_dump(configured: false)
      end

      data = client.usage
      render_json_dump(configured: true, data: data)
    rescue Client::ApiError => e
      render_json_error(e.message, status: e.status || 502)
    end

    def test
      text = params.require(:text).to_s
      client = Client.new
      unless client.configured?
        return render_json_error(I18n.t("harislab_moderation.api_key_missing"), status: 422)
      end

      result = client.moderate_text(text)
      flagged = ReasonFormatter.should_flag?(result)
      reason_output = flagged ? ReasonFormatter.format_reason(result) : "SAFE"

      render_json_dump(
        flagged: flagged,
        verdict: result[:verdict],
        categories: result[:categories],
        detected_language: result[:detected_language],
        translated_text: result[:translated_text],
        reason_output: reason_output
      )
    rescue Client::ApiError => e
      render_json_error(e.message, status: e.status || 502)
    end

    def resources
      force_refresh = params[:refresh].to_s == "1" || params[:refresh].to_s == "true"

      faqs = RemoteContent.fetch_faqs(force_refresh: force_refresh)
      help = RemoteContent.fetch_help(force_refresh: force_refresh)
      announcement = RemoteContent.fetch_announcement(force_refresh: force_refresh)

      if SiteSetting.harislab_moderation_enabled
        RemoteContent.sync_announcement_pm!(force_refresh: false)
      end

      dismissed = RemoteContent.announcement_dismissed?(
        user: current_user,
        announcement: announcement
      )

      render_json_dump(
        faqs: faqs,
        help: help,
        announcement: announcement,
        announcement_dismissed: dismissed
      )
    end

    def dismiss_announcement
      public_key = params.require(:public_key).to_s.strip
      RemoteContent.dismiss_announcement!(user: current_user, public_key: public_key)
      render_json_dump(success: true, public_key: public_key)
    end
  end
end
