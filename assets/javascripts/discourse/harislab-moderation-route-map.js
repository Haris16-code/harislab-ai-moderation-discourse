export default {
  resource: "admin.adminPlugins",
  path: "/plugins",
  map() {
    this.route("harislab-moderation", { path: "/harislab-moderation" });
  },
};
