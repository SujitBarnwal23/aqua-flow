import { buildApp } from "./app.js";
import { loadConfig } from "./config.js";

async function run(): Promise<void> {
  const config = loadConfig();
  const app = await buildApp();
  await app.listen({
    port: config.port,
    host: config.host
  });
}

run().catch((error) => {
  // eslint-disable-next-line no-console
  console.error(error);
  process.exit(1);
});
