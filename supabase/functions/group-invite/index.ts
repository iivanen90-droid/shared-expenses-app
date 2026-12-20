// Only redirects to a fixed application scheme. The URL fragment (invitation
// token) remains client-side and is inherited across the redirect.
Deno.serve((request: Request) => {
  const headers = { "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" };
  if (request.method !== "GET" && request.method !== "HEAD") {
    return new Response("Method not allowed", { status: 405, headers });
  }
  const flavor = new URL(request.url).searchParams.get("env");
  if (flavor !== "dev" && flavor !== "prod") {
    return new Response("Invalid invitation link", { status: 400, headers });
  }
  return new Response(null, {
    status: 302,
    headers: { ...headers, Location: `sharedexpenses-${flavor}://join` },
  });
});
