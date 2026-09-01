export default {
  resource: "admin.adminPlugins",
  path: "/plugins",

  map() {
    this.route("landing-pages", { path: "landing-pages" });
  },
};
