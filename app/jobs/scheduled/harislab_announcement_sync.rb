# frozen_string_literal: true

module ::Jobs
  class HarisLabAnnouncementSync < ::Jobs::Scheduled
    every 6.hours

    def execute(_args)
      return unless SiteSetting.harislab_moderation_enabled

      ::HarisLabModeration::RemoteContent.sync_announcement_pm!
    end
  end
end
