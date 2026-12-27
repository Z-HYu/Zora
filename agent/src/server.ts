import { getHealthStatus } from "./index";
import { getListenHostname, getListenPort } from "./host";
import { t } from "./i18n/locale";

const port = getListenPort();
const hostname = getListenHostname();

const server = Bun.serve({
  port,
  hostname,
  fetch(request) {
    const url = new URL(request.url);

    if (url.pathname === "/health" || url.pathname === "/version") {
      return Response.json(getHealthStatus());
    }

    return Response.json(
      {
        error: "not_found",
        message: t("host.noRoute", url.pathname)
      },
      { status: 404 }
    );
  }
});

console.log(
  `Zora agent runtime listening on http://${hostname}:${server.port}`
);
