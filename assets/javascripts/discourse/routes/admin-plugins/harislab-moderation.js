import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class AdminPluginsHarislabModerationRoute extends DiscourseRoute {
  async model() {
    const [usageRes, resourcesRes] = await Promise.allSettled([
      ajax("/admin/plugins/harislab-moderation/usage.json"),
      ajax("/admin/plugins/harislab-moderation/resources.json"),
    ]);

    const usage =
      usageRes.status === "fulfilled"
        ? usageRes.value
        : {
            configured: true,
            error:
              usageRes.reason?.jqXHR?.responseJSON?.errors?.[0] ||
              "Error loading usage from HarisLab Connect.",
          };

    const resources =
      resourcesRes.status === "fulfilled"
        ? resourcesRes.value
        : {
            faqs: null,
            help: null,
            announcement: null,
            announcement_dismissed: true,
          };

    return { usage, resources };
  }
}
