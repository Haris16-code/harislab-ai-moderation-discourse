# frozen_string_literal: true

require "rails_helper"

RSpec.describe "HarisLab Post & Edit Moderation" do
  fab!(:user) { Fabricate(:user, trust_level: TrustLevel[1]) }
  fab!(:topic) { Fabricate(:topic) }

  before do
    SiteSetting.harislab_moderation_enabled = true
    SiteSetting.harislab_api_key = "hl_test_key"
    SiteSetting.harislab_bypass_trust_level = "3"
    SiteSetting.harislab_moderate_edits = true
  end

  it "holds and flags a flagged post in hold_and_flag mode with reviewable attached to post and user" do
    SiteSetting.harislab_moderation_mode = "hold_and_flag"

    stub_request(:post, "https://connect.harislab.tech/v1/moderations")
      .to_return(
        status: 200,
        body: {
          id: "modr_1",
          model: "harislab-moderation-v1",
          results: [
            {
              flagged: true,
              verdict: "UNSAFE | HATE_HARASSMENT",
              detected_language: "en",
              categories: { harassment: true }
            }
          ]
        }.to_json
      )

    post = PostCreator.create!(user, topic_id: topic.id, raw: "Abusive test comment")
    post.reload

    expect(post.hidden).to eq(true)
    reviewable = ReviewableHarislabModeration.find_by(target: post)
    expect(reviewable).to be_present
    expect(reviewable.target_created_by).to eq(user)
    expect(reviewable.payload["reason_output"]).to include("UNSAFE | HATE_HARASSMENT")
  end

  it "blocks a post immediately in block_immediately mode with {reason_output}" do
    SiteSetting.harislab_moderation_mode = "block_immediately"

    stub_request(:post, "https://connect.harislab.tech/v1/moderations")
      .to_return(
        status: 200,
        body: {
          id: "modr_2",
          model: "harislab-moderation-v1",
          results: [
            {
              flagged: true,
              verdict: "UNSAFE | THREAT_ILLEGAL",
              detected_language: "en",
              categories: { threat_illegal: true }
            }
          ]
        }.to_json
      )

    manager = NewPostManager.new(user, topic_id: topic.id, raw: "Illegal threat content")
    result = manager.perform

    expect(result.success?).to eq(false)
    expect(result.errors.full_messages.join(" ")).to include("UNSAFE | THREAT_ILLEGAL")
  end

  it "moderates post edits when harislab_moderate_edits is enabled" do
    SiteSetting.harislab_moderation_mode = "hold_and_flag"

    stub_request(:post, "https://connect.harislab.tech/v1/moderations")
      .to_return(
        {
          status: 200,
          body: {
            id: "modr_safe",
            results: [{ flagged: false, verdict: "SAFE", categories: {} }]
          }.to_json
        },
        {
          status: 200,
          body: {
            id: "modr_edit",
            results: [
              {
                flagged: true,
                verdict: "UNSAFE | VIOLENCE_GORE",
                detected_language: "en",
                categories: { violence: true }
              }
            ]
          }.to_json
        }
      )

    post = PostCreator.create!(user, topic_id: topic.id, raw: "Clean initial comment")
    expect(post.reload.hidden).to eq(false)

    PostRevisor.new(post).revise!(user, raw: "Edited violent content")
    expect(post.reload.hidden).to eq(true)
    expect(ReviewableHarislabModeration.where(target: post).count).to eq(1)
  end
end
