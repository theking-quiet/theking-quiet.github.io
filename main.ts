// Moonlit Relics — entry point (Node.js 22.18+ / TypeScript)
// The game itself is a complete, original, single-file offline card game in
// moonlit-relics/index.html. Running `node main.ts` serves it locally with no dependencies;
// opening moonlit-relics/index.html directly in a desktop browser also works fully offline.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here: string = dirname(fileURLToPath(import.meta.url));
const port: number = Number(process.env.PORT ?? 4173);

export const game = {
  title: "Moonlit Relics",
  floors: 5,
  entry: "index.html",
  offline: true,
  controls: "Click a card, keys 1-7 to play, Space to end turn",
} as const;

const server = createServer(async (_req, res) => {
  try {
    const html: string = await readFile(join(here, "moonlit-relics", game.entry), "utf8");
    res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
    res.end(html);
  } catch {
    res.writeHead(500, { "content-type": "text/plain; charset=utf-8" });
    res.end("Moonlit Relics: moonlit-relics/index.html not found");
  }
});

server.listen(port, () => {
  console.log(`Moonlit Relics running at http://localhost:${port}/`);
});
