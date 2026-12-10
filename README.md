# HarisLab AI Moderation

**By HarisLab**

 >**Real-time AI-powered post, comment, edit, and image moderation across 100+ languages for Discourse.**

Powered by [HarisLab Connect](https://connect.harislab.tech) (`harislab-moderation-v1`), **HarisLab AI Moderation** moderates new topics, replies, post edits, and image uploads in real time.

---

## Claim 2,500 Free Credits Each Month

Start moderating for free with **2,500 monthly request credits** on the HarisLab Connect Starter plan, with no credit card required.

[Get Your Free API Key →](https://connect.harislab.tech/auth/register?product=moderation)


---

## Features

- **Real-Time Post & Reply Moderation:** Checks new topics and replies as they are submitted.
- **Full Edit Support:** Re-moderates posts and replies whenever users edit text or add images.
- **Direct Image Upload Scanning:** Scans uploaded images (`JPEG`, `PNG`, `WEBP`, up to 15 MB) via `POST /v1/moderate/upload` (processed in memory, never stored by HarisLab).
- **100+ Languages & Translations:** Automatically detects language and optionally translates non-English content for moderators in `/review`.
- **7-Class Safety Detection:**

| Verdict | Display Label | Category Key | Description |
| --- | --- | --- | --- |
| `SAFE` | Safe | — | Content is safe to publish. |
| `UNSAFE \| NSFW` | Adult \| NSFW Content | `sexual` | Sexually explicit or adult content. |
| `UNSAFE \| VIOLENCE_GORE` | Violence \| Gore | `violence` | Graphic violence, gore, or physical harm. |
| `UNSAFE \| WEAPONS_DRUGS` | Weapons \| Drugs | `weapons_drugs` | Illegal drugs, controlled substances, or weapons. |
| `UNSAFE \| HATE_HARASSMENT` | Hate Speech \| Harassment | `harassment` | Hate speech, slurs, bullying, or targeted harassment. |
| `UNSAFE \| SELF_HARM` | Self-Harm | `self-harm` | Suicide or self-harm encouragement/instruction. |
| `UNSAFE \| THREAT_ILLEGAL` | Threats \| Illegal Activity | `threat_illegal` | Credible threats or illegal acts. |

- **Flexible Moderation Modes:**
  - **Hold And Flag** *(Recommended)*: Hides the post immediately, creates a Review Queue item with the reason and flagged content (with automatic truncation and **Read More**), and notifies the author.
  - **Block Immediately**: Rejects unsafe posts, edits, and image uploads directly in the composer before saving.
  - **Flag Only**: Publishes the post normally, flags it in `/review`, and notifies the author.
- **Admin Dashboard (`/admin/plugins/harislab-moderation`):**
  - **Plan & Usage:** View your active plan, monthly credits used/remaining, request breakdown, and rate/payload limits (`GET /v1/usage`, 0 credits).
  - **Test Moderation:** Test sample text directly in the Admin UI (consumes 1 credit per test).
  - **Setup Guide:** Built-in setup instructions and safety class reference.
  - **Help & FAQs:** Live Help articles and FAQs synced from HarisLab Connect.
  - **Announcements:** Receive important plugin updates via Admin PM and a dismissible Markdown banner (synced with Discourse Notification panel dismissal).
- **Bypass & Resilience Controls:** Staff, trust-level, category, and group exemptions, `429 Retry-After` Sidekiq backoff, and configurable **HarisLab Fail Open** behavior.

---

## Installation

Add the plugin to your Discourse `containers/app.yml` under `hooks.after_code`:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/Haris16-code/harislab-ai-moderation-discourse.git
```

Then rebuild your Discourse container:

```bash
cd /var/discourse
./launcher rebuild app
```

---

## Quick Setup

1. [Get your free HarisLab Connect API key](https://connect.harislab.tech/auth/register?product=moderation) (2,500 free credits/month). Need help? See [Generating an API Key](https://support.harislab.tech/hc/harislab-ai-moderation/articles/1796583413-api-key-generation).
2. In Discourse, go to **Admin → Plugins → HarisLab AI Moderation** → **Plugin Settings**.
3. Paste your key into **HarisLab API Key**.
4. Choose your **HarisLab Moderation Mode** (**Hold And Flag**, **Block Immediately**, or **Flag Only**) and enable **HarisLab Moderation Enabled**.
5. Verify your connection in the **Test Moderation** tab.


---

## Useful Links

- **Get Free API Key (2,500 Credits/Month):** https://connect.harislab.tech/auth/register?product=moderation
- **Manage API Keys:** https://connect.harislab.tech/moderation/keys
- **Upgrade Plans (Pro & Business):** https://connect.harislab.tech/moderation/plan
- **Contact Support:** https://connect.harislab.tech/moderation/support
- **Generating an API Key Guide:** https://support.harislab.tech/hc/harislab-ai-moderation/articles/1796583413-api-key-generation
- **Privacy Policy:** https://connect.harislab.tech/legal/privacy
- **Terms of Service:** https://connect.harislab.tech/legal/terms