# frozen_string_literal: true

class ReviewableHarislabModeration < Reviewable
  include ReviewableActionBuilder

  def build_actions(actions, guardian, _args)
    return unless pending?
    return unless guardian.is_staff?

    actions.add(:approve_and_restore) do |action|
      action.icon = "check"
      action.label = "harislab_moderation.reviewables.actions.approve_and_restore.title"
      action.description = "harislab_moderation.reviewables.actions.approve_and_restore.description"
    end

    actions.add(:reject_and_delete) do |action|
      action.icon = "trash-can"
      action.label = "harislab_moderation.reviewables.actions.reject_and_delete.title"
      action.description = "harislab_moderation.reviewables.actions.reject_and_delete.description"
      action.confirm_message = "harislab_moderation.reviewables.actions.reject_and_delete.confirm"
    end

    if target_created_by.present? && !target_created_by.staff?
      actions.add(:silence_user) do |action|
        action.icon = "microphone-slash"
        action.label = "harislab_moderation.reviewables.actions.silence_user.title"
        action.description = "harislab_moderation.reviewables.actions.silence_user.description"
      end
    end

    actions.add(:ignore_flag) do |action|
      action.icon = "xmark"
      action.label = "harislab_moderation.reviewables.actions.ignore_flag.title"
      action.description = "harislab_moderation.reviewables.actions.ignore_flag.description"
    end
  end

  def perform_approve_and_restore(performed_by, _args)
    if target.is_a?(Post) && target.hidden?
      target.unhide!
    end
    create_result(:success, :approved)
  end

  def perform_reject_and_delete(performed_by, _args)
    if target.is_a?(Post) && !target.trashed?
      PostDestroyer.new(performed_by, target).destroy
    end
    create_result(:success, :rejected)
  end

  def perform_silence_user(performed_by, _args)
    if target.is_a?(Post) && !target.trashed?
      PostDestroyer.new(performed_by, target).destroy
    end

    if target_created_by.present? && !target_created_by.staff?
      UserSilencer.silence(
        target_created_by,
        performed_by,
        reason: payload&.dig("reason_output").presence || "HarisLab AI Moderation",
        message: :silenced_by_staff
      )
    end

    create_result(:success, :rejected)
  end

  def perform_ignore_flag(_performed_by, _args)
    create_result(:success, :ignored)
  end
end
