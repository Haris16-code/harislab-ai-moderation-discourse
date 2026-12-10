import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import DButton from "discourse/components/d-button";
import ReviewableCreatedBy from "discourse/components/reviewable/created-by";
import ReviewableTopicLink from "discourse/components/reviewable/topic-link";
import DCookText from "discourse/ui-kit/d-cook-text";
import { i18n } from "discourse-i18n";

const MAX_PREVIEW_CHARS = 300;
const MAX_PREVIEW_LINES = 5;

const VERDICT_LABELS = {
  SAFE: "Safe",
  UNSAFE: "Unsafe Content",
  "UNSAFE | NSFW": "Adult | NSFW Content",
  "UNSAFE | VIOLENCE_GORE": "Violence | Gore",
  "UNSAFE | WEAPONS_DRUGS": "Weapons | Drugs",
  "UNSAFE | HATE_HARASSMENT": "Hate Speech | Harassment",
  "UNSAFE | SELF_HARM": "Self-Harm",
  "UNSAFE | THREAT_ILLEGAL": "Threats | Illegal Activity",
};

const CATEGORY_LABELS = {
  sexual: "Adult / NSFW",
  violence: "Violence",
  harassment: "Harassment",
  hate: "Hate Speech",
  "self-harm": "Self-Harm",
  weapons_drugs: "Weapons & Drugs",
  threat_illegal: "Threats & Illegal",
};

export default class ReviewableHarislabModeration extends Component {
  @tracked isExpanded = false;

  get readableVerdict() {
    const raw = (this.args.reviewable?.payload?.verdict || "").trim();
    if (!raw) {
      return "Flagged Content";
    }
    return (
      VERDICT_LABELS[raw] ||
      raw
        .replace(/^UNSAFE\s*\|\s*/, "")
        .replace(/_/g, " ")
        .replace(/\b\w/g, (c) => c.toUpperCase())
    );
  }

  get contentTypeLabel() {
    const r = this.args.reviewable;
    if (r?.payload?.content_type) {
      return r.payload.content_type;
    }
    if (r?.post_number != null) {
      return r.post_number === 1 ? "Post" : "Reply";
    }
    return null;
  }

  get readableTrigger() {
    const eventType = this.args.reviewable?.payload?.event_type;
    const typeLabel = this.contentTypeLabel || "Content";
    if (eventType === "post_created") {
      return `New ${typeLabel}`;
    }
    if (eventType === "post_edited") {
      return `Edited ${typeLabel}`;
    }
    return eventType || null;
  }

  get readableReason() {
    let reason = (this.args.reviewable?.payload?.reason_output || "").trim();
    if (!reason) {
      return null;
    }

    // Strip any legacy "; Language: xx" suffix
    reason = reason.replace(/;\s*Language:\s*[^)]+/gi, "");
    reason = reason.replace(/\(Language:\s*[^)]+\)/gi, "");

    // Mask raw verdict prefixes in legacy records
    for (const [rawKey, label] of Object.entries(VERDICT_LABELS)) {
      if (reason.startsWith(rawKey)) {
        reason = label + reason.slice(rawKey.length);
        break;
      }
    }

    // Mask "Categories: a, b" in legacy records
    reason = reason.replace(/Categories:\s*([^)]+)/i, (_, list) => {
      const mapped = list
        .split(",")
        .map((c) => c.trim())
        .filter(Boolean)
        .map(
          (c) =>
            CATEGORY_LABELS[c] ||
            c.replace(/[_-]/g, " ").replace(/\b\w/g, (ch) => ch.toUpperCase())
        );
      return mapped.join(", ");
    });

    return reason.trim();
  }

  get fullContent() {
    const r = this.args.reviewable;
    return (
      r?.raw ||
      r?.payload?.post_raw ||
      r?.post?.raw ||
      ""
    ).trim();
  }

  get isLongContent() {
    const text = this.fullContent;
    if (!text) {
      return false;
    }
    return (
      text.length > MAX_PREVIEW_CHARS ||
      text.split("\n").length > MAX_PREVIEW_LINES
    );
  }

  get displayedContent() {
    const text = this.fullContent;
    if (!text || this.isExpanded || !this.isLongContent) {
      return text;
    }

    const lines = text.split("\n");
    let preview =
      lines.length > MAX_PREVIEW_LINES
        ? lines.slice(0, MAX_PREVIEW_LINES).join("\n")
        : text;

    if (preview.length > MAX_PREVIEW_CHARS) {
      preview = preview.slice(0, MAX_PREVIEW_CHARS).trimEnd();
    }

    return `${preview}…`;
  }

  get toggleLabel() {
    return this.isExpanded
      ? "review.types.reviewable_harislab_moderation.show_less"
      : "review.types.reviewable_harislab_moderation.read_more";
  }

  @action
  toggleExpand() {
    this.isExpanded = !this.isExpanded;
  }

  <template>
    <div class="reviewable-harislab-moderation-details">
      <div class="harislab-review-meta">
        <span class="harislab-review-badge">
          {{this.readableVerdict}}
        </span>
        {{#if this.readableTrigger}}
          <span class="harislab-review-trigger">
            ({{this.readableTrigger}})
          </span>
        {{/if}}
      </div>

      {{#if this.readableReason}}
        <p class="harislab-review-reason">
          <strong>{{i18n "review.types.reviewable_harislab_moderation.reason"}}:</strong>
          {{this.readableReason}}
        </p>
      {{/if}}

      {{#if @reviewable.payload.translated_text}}
        <p>
          <strong>{{i18n "review.types.reviewable_harislab_moderation.translated_text"}}:</strong>
          {{@reviewable.payload.translated_text}}
        </p>
      {{/if}}

      <div class="post-contents-wrapper">
        <div class="harislab-review-post-header">
          <ReviewableCreatedBy @user={{@reviewable.target_created_by}} />
          <ReviewableTopicLink @reviewable={{@reviewable}} />
        </div>

        {{#if this.fullContent}}
          <div class="harislab-review-content-box">
            <div class="harislab-review-content-label">
              <span>{{i18n "review.types.reviewable_harislab_moderation.flagged_content"}}</span>
              {{#if this.contentTypeLabel}}
                <span class="harislab-review-type-badge">
                  {{this.contentTypeLabel}}
                </span>
              {{/if}}
            </div>
            <div class="post-body">
              <DCookText @rawText={{this.displayedContent}} />
            </div>
            {{#if this.isLongContent}}
              <div class="harislab-review-read-more">
                <DButton
                  @action={{this.toggleExpand}}
                  @label={{this.toggleLabel}}
                  class="btn-flat btn-small"
                />
              </div>
            {{/if}}
          </div>
        {{/if}}
      </div>
    </div>
  </template>
}
