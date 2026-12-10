# frozen_string_literal: true

require "json"
require "net/http"
require "securerandom"
require "uri"

module ::HarisLabModeration
  class Client
    MODEL = "harislab-moderation-v1"
    BASE_URL = "https://connect.harislab.tech/v1"
    MAX_IMAGE_BYTES = 15 * 1024 * 1024
    MAX_BATCH_SIZE = 16
    SUPPORTED_IMAGE_TYPES = {
      ".jpg" => "image/jpeg",
      ".jpeg" => "image/jpeg",
      ".png" => "image/png",
      ".webp" => "image/webp"
    }.freeze

    class ConfigurationError < StandardError; end

    class ApiError < StandardError
      attr_reader :status, :code

      def initialize(message, status: nil, code: nil)
        super(message)
        @status = status
        @code = code
      end
    end

    class RateLimitError < ApiError
      attr_reader :retry_after_seconds

      def initialize(message, retry_after_seconds: 15, status: 429, code: "rate_limit_exceeded")
        super(message, status: status, code: code)
        @retry_after_seconds = retry_after_seconds.to_i
      end
    end

    def initialize(
      api_key: SiteSetting.harislab_api_key,
      base_url: BASE_URL,
      timeout_seconds: SiteSetting.harislab_request_timeout_seconds
    )
      @api_key = api_key.to_s.strip
      @base_url = base_url.to_s.strip.chomp("/")
      @timeout_seconds = [timeout_seconds.to_i, 2].max
    end

    def configured?
      !@api_key.empty?
    end

    def moderate_text(text)
      ensure_configured!
      payload = { model: MODEL, input: text.to_s }
      data = post_json("/moderations", payload)
      first_result = Array(data["results"]).first || data
      normalize_result(first_result, parent_id: data["id"])
    end

    def moderate_upload(file_path:, filename: nil, content_type: nil, text: nil, translate: false)
      ensure_configured!
      raise ApiError, "Image file not found" unless File.exist?(file_path)

      file_size = File.size(file_path)
      if file_size > MAX_IMAGE_BYTES
        raise ApiError, "Image exceeds 15 MB HarisLab upload limit (#{file_size} bytes)"
      end

      resolved_name = filename.presence || File.basename(file_path)
      resolved_type = resolve_image_content_type(resolved_name, content_type)
      raise ApiError, "Unsupported image type for HarisLab moderation" if resolved_type.nil?

      fields = []
      fields << ["text", text.to_s] if text.present?
      fields << ["translate", "true"] if translate

      file_part = {
        name: "file",
        filename: resolved_name,
        content_type: resolved_type,
        data: File.binread(file_path)
      }

      data = post_multipart("/moderate/upload", fields: fields, file_part: file_part)
      normalize_result(data, parent_id: data["id"])
    end

    def moderate_batch(items)
      ensure_configured!
      batch = Array(items).first(MAX_BATCH_SIZE)
      return [] if batch.empty?

      data = post_json("/moderations/batch", { items: batch })
      results = Array(data["results"])
      results.map { |item| normalize_result(item, parent_id: data["id"]) }
    end

    def usage
      ensure_configured!
      get_json("/usage")
    end

    private

    def ensure_configured!
      raise ConfigurationError, I18n.t("harislab_moderation.api_key_missing") unless configured?
    end

    def build_uri(path)
      URI.parse("#{@base_url}#{path}")
    end

    def get_json(path)
      uri = build_uri(path)
      request = Net::HTTP::Get.new(uri)
      apply_auth_headers(request)
      perform_request(uri, request)
    end

    def post_json(path, body)
      uri = build_uri(path)
      request = Net::HTTP::Post.new(uri)
      apply_auth_headers(request)
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(body)
      perform_request(uri, request)
    end

    def post_multipart(path, fields:, file_part:)
      uri = build_uri(path)
      boundary = "----HarisLabBoundary#{SecureRandom.hex(16)}"

      body = +""
      body.force_encoding(Encoding::BINARY)

      fields.each do |name, value|
        body << "--#{boundary}\r\n"
        body << "Content-Disposition: form-data; name=\"#{name}\"\r\n\r\n"
        body << value.to_s.dup.force_encoding(Encoding::BINARY)
        body << "\r\n"
      end

      safe_filename = file_part[:filename].to_s.gsub('"', "")
      body << "--#{boundary}\r\n"
      body << "Content-Disposition: form-data; name=\"#{file_part[:name]}\"; filename=\"#{safe_filename}\"\r\n"
      body << "Content-Type: #{file_part[:content_type]}\r\n\r\n"
      body << file_part[:data].dup.force_encoding(Encoding::BINARY)
      body << "\r\n--#{boundary}--\r\n"

      request = Net::HTTP::Post.new(uri)
      apply_auth_headers(request)
      request["Content-Type"] = "multipart/form-data; boundary=#{boundary}"
      request.body = body
      perform_request(uri, request)
    end

    def apply_auth_headers(request)
      request["Authorization"] = "Bearer #{@api_key}"
      request["Accept"] = "application/json"
      request["User-Agent"] = "Discourse-HarisLab-Moderation-AI/1.0.0"
    end

    def perform_request(uri, request)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = @timeout_seconds
      http.read_timeout = @timeout_seconds

      response = http.request(request)
      parsed = parse_json_safe(response.body)
      status = response.code.to_i

      if status == 429
        retry_after = response["Retry-After"] || parsed.dig("error", "retry_after_seconds") || 15
        msg = parsed.dig("error", "message") || "HarisLab rate limit exceeded"
        raise RateLimitError.new(msg, retry_after_seconds: retry_after, status: status)
      end

      if status >= 400
        msg = parsed.dig("error", "message") || "HarisLab API HTTP #{status}"
        code = parsed.dig("error", "code")
        raise ApiError.new(msg, status: status, code: code)
      end

      parsed
    rescue JSON::ParserError => e
      raise ApiError.new("Invalid JSON from HarisLab API: #{e.message}")
    rescue Timeout::Error, Errno::ECONNREFUSED, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
      raise ApiError.new("HarisLab API network error: #{e.message}")
    end

    def parse_json_safe(body)
      return {} if body.nil? || body.strip.empty?
      JSON.parse(body)
    end

    def resolve_image_content_type(filename, provided_type)
      return provided_type if SUPPORTED_IMAGE_TYPES.values.include?(provided_type)

      ext = File.extname(filename.to_s).downcase
      SUPPORTED_IMAGE_TYPES[ext]
    end

    def normalize_result(result, parent_id: nil)
      categories = result["categories"].is_a?(Hash) ? result["categories"] : {}
      {
        id: result["id"] || parent_id,
        flagged: result["flagged"] == true,
        verdict: result["verdict"].presence || (result["flagged"] ? "UNSAFE" : "SAFE"),
        categories: categories,
        detected_language: result["detected_language"],
        translated_text: result["translated_text"]
      }
    end
  end
end
