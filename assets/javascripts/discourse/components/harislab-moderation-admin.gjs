import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { LinkTo } from "@ember/routing";
import DButton from "discourse/components/d-button";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DCookText from "discourse/ui-kit/d-cook-text";
import { i18n } from "discourse-i18n";

export default class HarislabModerationAdmin extends Component {
  @tracked activeTab = "dashboard";
  @tracked testText = "";
  @tracked testResult = null;
  @tracked isTesting = false;
  @tracked isRefreshing = false;
  @tracked isRefreshingResources = false;
  @tracked isDismissing = false;
  @tracked refreshedUsage = null;
  @tracked refreshedResources = null;
  @tracked locallyDismissedKey = null;

  get currentUsage() {
    return this.refreshedUsage ?? this.args.model?.usage;
  }

  get currentResources() {
    return this.refreshedResources ?? this.args.model?.resources;
  }

  get activeAnnouncement() {
    const ann = this.currentResources?.announcement;
    if (!ann || ann.active === false || !ann.public_key) {
      return null;
    }
    if (this.currentResources?.announcement_dismissed) {
      return null;
    }
    if (this.locallyDismissedKey === ann.public_key) {
      return null;
    }
    return ann;
  }

  get announcementSeverityClass() {
    const severity = this.activeAnnouncement?.severity;
    if (severity === "warning") {
      return "alert-warning";
    }
    if (severity === "important") {
      return "alert-error";
    }
    return "alert-info";
  }

  get helpSections() {
    return this.currentResources?.help?.sections || [];
  }

  get faqItems() {
    return this.currentResources?.faqs?.faqs || [];
  }

  get hasHelpOrFaqs() {
    return this.helpSections.length > 0 || this.faqItems.length > 0;
  }

  get isDashboardTab() {
    return this.activeTab === "dashboard";
  }

  get isTestTab() {
    return this.activeTab === "test";
  }

  get isGuideTab() {
    return this.activeTab === "guide";
  }

  get isHelpFaqsTab() {
    return this.activeTab === "help_faqs";
  }

  get usagePercentClamped() {
    const pct = Number(this.currentUsage?.data?.usage?.usage_percent ?? 0);
    return Math.max(0, Math.min(100, pct));
  }

  get formattedPeriodStart() {
    const raw = this.currentUsage?.data?.usage?.period_start;
    if (!raw) {
      return "—";
    }
    return raw.split("T")[0];
  }

  @action
  selectTab(tab, event) {
    event?.preventDefault();
    this.activeTab = tab;
  }

  @action
  updateTestText(event) {
    this.testText = event.target.value;
  }

  @action
  async refreshUsage() {
    this.isRefreshing = true;
    try {
      this.refreshedUsage = await ajax(
        "/admin/plugins/harislab-moderation/usage.json"
      );
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.isRefreshing = false;
    }
  }

  @action
  async refreshResources() {
    this.isRefreshingResources = true;
    try {
      this.refreshedResources = await ajax(
        "/admin/plugins/harislab-moderation/resources.json?refresh=1"
      );
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.isRefreshingResources = false;
    }
  }

  @action
  async dismissAnnouncement() {
    const pubKey = this.activeAnnouncement?.public_key;
    if (!pubKey) {
      return;
    }

    this.isDismissing = true;
    try {
      await ajax("/admin/plugins/harislab-moderation/dismiss-announcement.json", {
        type: "POST",
        data: { public_key: pubKey },
      });
      this.locallyDismissedKey = pubKey;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.isDismissing = false;
    }
  }

  @action
  async runTest() {
    if (!this.testText.trim()) {
      return;
    }

    this.isTesting = true;
    this.testResult = null;
    try {
      this.testResult = await ajax(
        "/admin/plugins/harislab-moderation/test.json",
        {
          type: "POST",
          data: { text: this.testText },
        }
      );
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.isTesting = false;
    }
  }

  <template>
    <div class="harislab-moderation-admin">
      <div class="harislab-header">
        <div>
          <h2>{{i18n "harislab_moderation.title"}}</h2>
          <p class="harislab-subtitle">{{i18n "harislab_moderation.subtitle"}}</p>
        </div>
        <div class="harislab-header-actions">
          <LinkTo
            @route="adminSiteSettingsCategory"
            @model="plugins"
            @query={{hash filter="harislab"}}
            class="btn btn-default"
          >
            {{i18n "harislab_moderation.settings_button"}}
          </LinkTo>
          <LinkTo @route="review" class="btn btn-primary">
            {{i18n "harislab_moderation.review_queue_button"}}
          </LinkTo>
        </div>
      </div>

      {{#if this.activeAnnouncement}}
        <div class="alert {{this.announcementSeverityClass}} harislab-announcement-banner">
          <div class="harislab-announcement-header">
            <strong>{{this.activeAnnouncement.title}}</strong>
            <DButton
              @action={{this.dismissAnnouncement}}
              @label="harislab_moderation.dismiss_announcement"
              @disabled={{this.isDismissing}}
              class="btn-flat btn-small"
            />
          </div>
          {{#if this.activeAnnouncement.body_markdown}}
            <div class="harislab-announcement-body">
              <DCookText @rawText={{this.activeAnnouncement.body_markdown}} />
            </div>
          {{/if}}
          {{#if this.activeAnnouncement.cta_url}}
            <div class="harislab-announcement-cta">
              <a
                href={{this.activeAnnouncement.cta_url}}
                target="_blank"
                rel="noopener noreferrer"
                class="btn btn-small btn-default"
              >
                {{#if this.activeAnnouncement.cta_label}}
                  {{this.activeAnnouncement.cta_label}}
                {{else}}
                  {{this.activeAnnouncement.cta_url}}
                {{/if}}
              </a>
            </div>
          {{/if}}
        </div>
      {{/if}}

      <div class="admin-controls">
        <nav>
          <ul class="nav nav-pills">
            <li>
              <a
                href="#dashboard"
                class={{if this.isDashboardTab "active"}}
                {{on "click" (fn this.selectTab "dashboard")}}
              >
                {{i18n "harislab_moderation.tab_dashboard"}}
              </a>
            </li>
            <li>
              <a
                href="#test"
                class={{if this.isTestTab "active"}}
                {{on "click" (fn this.selectTab "test")}}
              >
                {{i18n "harislab_moderation.tab_test"}}
              </a>
            </li>
            <li>
              <a
                href="#guide"
                class={{if this.isGuideTab "active"}}
                {{on "click" (fn this.selectTab "guide")}}
              >
                {{i18n "harislab_moderation.tab_guide"}}
              </a>
            </li>
            <li>
              <a
                href="#help-faqs"
                class={{if this.isHelpFaqsTab "active"}}
                {{on "click" (fn this.selectTab "help_faqs")}}
              >
                {{i18n "harislab_moderation.tab_help_faqs"}}
              </a>
            </li>
          </ul>
        </nav>
      </div>

      {{#if this.isDashboardTab}}
        {{#if this.currentUsage.configured}}
          {{#if this.currentUsage.data}}
            <div class="harislab-card">
              <div class="harislab-card-header">
                <h3>{{i18n "harislab_moderation.plan_title"}}</h3>
                <DButton
                  @action={{this.refreshUsage}}
                  @label="harislab_moderation.refresh_usage"
                  @disabled={{this.isRefreshing}}
                  class="btn-small"
                />
              </div>

              <div class="harislab-stats-grid">
                <div class="harislab-stat">
                  <span class="harislab-stat-label">{{i18n "harislab_moderation.plan_name"}}</span>
                  <span class="harislab-stat-value">{{this.currentUsage.data.plan.name}}</span>
                </div>
                <div class="harislab-stat">
                  <span class="harislab-stat-label">{{i18n "harislab_moderation.credits_remaining"}}</span>
                  <span class="harislab-stat-value">{{this.currentUsage.data.usage.credits_remaining}}</span>
                </div>
                <div class="harislab-stat">
                  <span class="harislab-stat-label">{{i18n "harislab_moderation.credits_used"}}</span>
                  <span class="harislab-stat-value">{{this.currentUsage.data.usage.credits_used}} / {{this.currentUsage.data.limits.monthly_credits}}</span>
                </div>
                <div class="harislab-stat">
                  <span class="harislab-stat-label">{{i18n "harislab_moderation.usage_percent"}}</span>
                  <span class="harislab-stat-value">{{this.usagePercentClamped}}%</span>
                </div>
              </div>

              <div class="harislab-meta-row">
                <span><strong>{{i18n "harislab_moderation.period_start"}}:</strong> {{this.formattedPeriodStart}}</span>
                <span><strong>{{i18n "harislab_moderation.total_requests"}}:</strong> {{this.currentUsage.data.usage.total_requests}}</span>
                <span><strong>{{i18n "harislab_moderation.moderation_requests"}}:</strong> {{this.currentUsage.data.usage.moderation_requests}}</span>
                <span><strong>{{i18n "harislab_moderation.translation_requests"}}:</strong> {{this.currentUsage.data.usage.translation_requests}}</span>
              </div>

              {{#if this.currentUsage.data.plan.features.length}}
                <div class="harislab-features">
                  <h4>{{i18n "harislab_moderation.plan_features"}}</h4>
                  <ul>
                    {{#each this.currentUsage.data.plan.features as |feature|}}
                      <li>{{feature}}</li>
                    {{/each}}
                  </ul>
                </div>
              {{/if}}

              <div class="harislab-limits-section">
                <h4>{{i18n "harislab_moderation.rate_limits"}}</h4>
                <div class="harislab-limits-row">
                  <span><strong>{{i18n "harislab_moderation.text_rpm"}}:</strong> {{this.currentUsage.data.limits.text_rpm}}/min</span>
                  <span><strong>{{i18n "harislab_moderation.image_rpm"}}:</strong> {{this.currentUsage.data.limits.image_rpm}}/min</span>
                  <span><strong>{{i18n "harislab_moderation.max_batch"}}:</strong> {{this.currentUsage.data.limits.max_batch_size}}</span>
                  <span><strong>{{i18n "harislab_moderation.max_text_chars"}}:</strong> {{this.currentUsage.data.limits.max_text_chars}}</span>
                  <span><strong>{{i18n "harislab_moderation.max_image_mb"}}:</strong> {{this.currentUsage.data.limits.max_image_mb}} MB</span>
                  <span><strong>{{i18n "harislab_moderation.max_api_keys"}}:</strong> {{this.currentUsage.data.limits.max_api_keys}}</span>
                </div>
              </div>
            </div>
          {{else}}
            <div class="alert alert-error">
              {{#if this.currentUsage.error}}
                {{this.currentUsage.error}}
              {{else}}
                {{i18n "harislab_moderation.error_loading_usage"}}
              {{/if}}
            </div>
          {{/if}}
        {{else}}
          <div class="alert alert-info">
            {{i18n "harislab_moderation.not_configured"}}
          </div>
        {{/if}}
      {{/if}}

      {{#if this.isTestTab}}
        {{#if this.currentUsage.configured}}
          <div class="harislab-card">
            <h3>{{i18n "harislab_moderation.test_title"}}</h3>
            <p class="harislab-subtitle">{{i18n "harislab_moderation.test_credit_note"}}</p>
            <textarea
              class="harislab-test-input"
              rows="3"
              value={{this.testText}}
              placeholder={{i18n "harislab_moderation.test_placeholder"}}
              {{on "input" this.updateTestText}}
            ></textarea>
            <div class="harislab-test-actions">
              <DButton
                @action={{this.runTest}}
                @label="harislab_moderation.test_button"
                @disabled={{this.isTesting}}
                class="btn-primary"
              />
            </div>

            {{#if this.testResult}}
              <div class="harislab-test-result {{if this.testResult.flagged 'is-flagged' 'is-safe'}}">
                <div class="harislab-badge">
                  {{#if this.testResult.flagged}}
                    {{i18n "harislab_moderation.test_flagged"}}
                  {{else}}
                    {{i18n "harislab_moderation.test_safe"}}
                  {{/if}}
                </div>
                <p><strong>{{i18n "harislab_moderation.verdict"}}:</strong> {{this.testResult.verdict}}</p>
                <p><strong>{{i18n "harislab_moderation.reason_output"}}:</strong> {{this.testResult.reason_output}}</p>
                {{#if this.testResult.translated_text}}
                  <p><strong>{{i18n "harislab_moderation.translated_text"}}:</strong> {{this.testResult.translated_text}}</p>
                {{/if}}
              </div>
            {{/if}}
          </div>
        {{else}}
          <div class="alert alert-info">
            {{i18n "harislab_moderation.not_configured"}}
          </div>
        {{/if}}
      {{/if}}

      {{#if this.isGuideTab}}
        <div class="harislab-card harislab-guide">
          <h3>{{i18n "harislab_moderation.guide_title"}}</h3>

          <div class="harislab-guide-section">
            <h4>{{i18n "harislab_moderation.guide_setup_title"}}</h4>
            <ol>
              <li>
                {{i18n "harislab_moderation.guide_setup_step1"}}
                (<a
                  href="https://support.harislab.tech/hc/harislab-ai-moderation/articles/1796583413-api-key-generation"
                  target="_blank"
                  rel="noopener noreferrer"
                >{{i18n "harislab_moderation.guide_api_key_article"}}</a>)
              </li>
              <li>{{i18n "harislab_moderation.guide_setup_step2"}}</li>
              <li>{{i18n "harislab_moderation.guide_setup_step3"}}</li>
            </ol>
          </div>

          <div class="harislab-guide-section">
            <h4>{{i18n "harislab_moderation.guide_modes_title"}}</h4>
            <ul>
              <li>{{i18n "harislab_moderation.guide_mode_hold"}}</li>
              <li>{{i18n "harislab_moderation.guide_mode_block"}}</li>
              <li>{{i18n "harislab_moderation.guide_mode_flag"}}</li>
            </ul>
          </div>

          <div class="harislab-guide-section">
            <h4>{{i18n "harislab_moderation.guide_coverage_title"}}</h4>
            <ul>
              <li>{{i18n "harislab_moderation.guide_coverage_posts"}}</li>
              <li>{{i18n "harislab_moderation.guide_coverage_images"}}</li>
              <li>{{i18n "harislab_moderation.guide_coverage_languages"}}</li>
            </ul>
          </div>

          <div class="harislab-guide-section">
            <h4>{{i18n "harislab_moderation.guide_classes_title"}}</h4>
            <table class="harislab-safety-table">
              <thead>
                <tr>
                  <th>{{i18n "harislab_moderation.guide_classes_col_verdict"}}</th>
                  <th>{{i18n "harislab_moderation.guide_classes_col_label"}}</th>
                  <th>{{i18n "harislab_moderation.guide_classes_col_category"}}</th>
                  <th>{{i18n "harislab_moderation.guide_classes_col_desc"}}</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <td><code>SAFE</code></td>
                  <td>Safe</td>
                  <td>—</td>
                  <td>Content is safe to publish.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | NSFW</code></td>
                  <td>Adult | NSFW Content</td>
                  <td><code>sexual</code></td>
                  <td>Sexually explicit or adult content.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | VIOLENCE_GORE</code></td>
                  <td>Violence | Gore</td>
                  <td><code>violence</code></td>
                  <td>Graphic violence, gore, or physical harm.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | WEAPONS_DRUGS</code></td>
                  <td>Weapons | Drugs</td>
                  <td><code>weapons_drugs</code></td>
                  <td>Illegal drugs, controlled substances, or weapons.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | HATE_HARASSMENT</code></td>
                  <td>Hate Speech | Harassment</td>
                  <td><code>harassment</code></td>
                  <td>Hate speech, slurs, bullying, or targeted harassment.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | SELF_HARM</code></td>
                  <td>Self-Harm</td>
                  <td><code>self-harm</code></td>
                  <td>Suicide or self-harm encouragement/instruction.</td>
                </tr>
                <tr>
                  <td><code>UNSAFE | THREAT_ILLEGAL</code></td>
                  <td>Threats | Illegal Activity</td>
                  <td><code>threat_illegal</code></td>
                  <td>Credible threats or illegal acts.</td>
                </tr>
              </tbody>
            </table>
          </div>

          <div class="harislab-guide-section">
            <h4>{{i18n "harislab_moderation.guide_resilience_title"}}</h4>
            <p>{{i18n "harislab_moderation.guide_resilience_desc"}}</p>
          </div>
        </div>
      {{/if}}

      {{#if this.isHelpFaqsTab}}
        <div class="harislab-card">
          <div class="harislab-card-header">
            <h3>{{i18n "harislab_moderation.tab_help_faqs"}}</h3>
            <DButton
              @action={{this.refreshResources}}
              @label="harislab_moderation.refresh_resources"
              @disabled={{this.isRefreshingResources}}
              class="btn-small"
            />
          </div>

          {{#if this.hasHelpOrFaqs}}
            {{#if this.helpSections.length}}
              <div class="harislab-help-list">
                <h4>{{i18n "harislab_moderation.help_section_title"}}</h4>
                {{#each this.helpSections as |section|}}
                  <div class="harislab-help-item">
                    <h5>{{section.title}}</h5>
                    {{#if section.summary}}
                      <p class="harislab-help-summary">{{section.summary}}</p>
                    {{/if}}
                    {{#if section.body_markdown}}
                      <DCookText @rawText={{section.body_markdown}} />
                    {{/if}}
                  </div>
                {{/each}}
              </div>
            {{/if}}

            {{#if this.faqItems.length}}
              <div class="harislab-faq-list">
                <h4>{{i18n "harislab_moderation.faqs_section_title"}}</h4>
                {{#each this.faqItems as |faq|}}
                  <details class="harislab-faq-item">
                    <summary>
                      {{#if faq.category}}
                        <span class="harislab-faq-category">{{faq.category}}</span>
                      {{/if}}
                      <span>{{faq.question}}</span>
                    </summary>
                    <div class="harislab-faq-answer">
                      <DCookText @rawText={{faq.answer_markdown}} />
                    </div>
                  </details>
                {{/each}}
              </div>
            {{/if}}
          {{else}}
            <div class="alert alert-info">
              {{i18n "harislab_moderation.resources_unavailable"}}
            </div>
          {{/if}}
        </div>
      {{/if}}

      <div class="harislab-legal-footer">
        <a
          href="https://connect.harislab.tech/legal/privacy"
          target="_blank"
          rel="noopener noreferrer"
        >
          {{i18n "harislab_moderation.privacy_policy"}}
        </a>
        <span>·</span>
        <a
          href="https://connect.harislab.tech/legal/terms"
          target="_blank"
          rel="noopener noreferrer"
        >
          {{i18n "harislab_moderation.terms_of_service"}}
        </a>
        <span>·</span>
        <a
          href="https://github.com/Haris16-code/harislab-ai-moderation-discourse"
          target="_blank"
          rel="noopener noreferrer"
        >
          {{i18n "harislab_moderation.view_source_github"}}
        </a>
      </div>
    </div>
  </template>
}
