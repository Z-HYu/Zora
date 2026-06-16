import { getHealthStatus } from "./index";

const port = Number(Bun.env['ZORA_AGENT_PORT'] ?? 4767);

const server = Bun.serve({
  port,
  fetch(request) {
    const url = new URL(request.url);

    if (url.pathname === "/health" || url.pathname === "/version") {
      return Response.json(getHealthStatus());
    }

    return Response.json(
      {
        error: "not_found",
        message: `No route for ${url.pathname}`
      },
      { status: 404 }
    );
  }
});

console.log(`Zora agent runtime listening on http://localhost:${server.port}`);
