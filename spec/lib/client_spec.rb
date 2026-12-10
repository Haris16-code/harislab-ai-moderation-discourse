# frozen_string_literal: true

require "rails_helper"

RSpec.describe HarisLabModeration::Client do
  let(:api_key) { "hl_test_key_123" }
  let(:client) { described_class.new(api_key: api_key, base_url: "https://connect.harislab.tech/v1") }

  before do
    SiteSetting.harislab_api_key = api_key
  end

  describe "#moderate_text" do
    it "parses a SAFE response from /v1/moderations" do
      stub_request(:post, "https://connect.harislab.tech/v1/moderations")
        .with(
          headers: { "Authorization" => "Bearer #{api_key}" },
          body: { model: "harislab-moderation-v1", input: "Hello world" }.to_json
        )
        .to_return(
          status: 200,
          body: {
            id: "modr_123",
            model: "harislab-moderation-v1",
            results: [
              {
                flagged: false,
                verdict: "SAFE",
                detected_language: "en",
                categories: {
                  sexual: false,
                  violence: false,
                  harassment: false,
                  "self-harm": false,
                  weapons_drugs: false,
                  threat_illegal: false
                }
              }
            ]
          }.to_json
        )

      res = client.moderate_text("Hello world")
      expect(res[:flagged]).to eq(false)
      expect(res[:verdict]).to eq("SAFE")
      expect(res[:detected_language]).to eq("en")
    end

    it "raises RateLimitError with retry_after_seconds on HTTP 429" do
      stub_request(:post, "https://connect.harislab.tech/v1/moderations")
        .to_return(
          status: 429,
          headers: { "Retry-After" => "14" },
          body: {
            error: {
              code: "rate_limit_exceeded",
              message: "Rate limit exceeded",
              retry_after_seconds: 14
            }
          }.to_json
        )

      expect { client.moderate_text("test") }.to raise_error(HarisLabModeration::Client::RateLimitError) do |err|
        expect(err.retry_after_seconds).to eq(14)
      end
    end
  end

  describe "#moderate_upload" do
    it "normalizes top-level response from /v1/moderate/upload" do
      Tempfile.create(["sample", ".png"]) do |tmp|
        tmp.binmode
        tmp.write("PNGDATA")
        tmp.flush

        stub_request(:post, "https://connect.harislab.tech/v1/moderate/upload")
          .to_return(
            status: 200,
            body: {
              id: "modu_9c8b7a6d5e4f",
              model: "harislab-moderation-v1",
              flagged: true,
              verdict: "UNSAFE | NSFW",
              categories: {
                sexual: true,
                violence: false,
                harassment: false,
                "self-harm": false,
                weapons_drugs: false,
                threat_illegal: false
              }
            }.to_json
          )

        res = client.moderate_upload(file_path: tmp.path, filename: "sample.png", content_type: "image/png")
        expect(res[:flagged]).to eq(true)
        expect(res[:verdict]).to eq("UNSAFE | NSFW")
        expect(res[:categories]["sexual"]).to eq(true)
      end
    end
  end

  describe "#usage" do
    it "fetches plan and usage from /v1/usage" do
      stub_request(:get, "https://connect.harislab.tech/v1/usage")
        .to_return(
          status: 200,
          body: {
            object: "usage",
            plan: { key: "pro", name: "Pro" },
            usage: { credits_remaining: 48750 }
          }.to_json
        )

      data = client.usage
      expect(data.dig("plan", "name")).to eq("Pro")
      expect(data.dig("usage", "credits_remaining")).to eq(48750)
    end
  end
end
