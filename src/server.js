const { createPool, waitForDatabase } = require('./db');
const { createApp } = require('./app');

const port = Number(process.env.PORT) || 3000;
const pool = createPool();

async function main() {
  await waitForDatabase(pool);
  const server = createApp(pool).listen(port, () => {
    console.log(`notes api listening on :${port}`);
  });

  for (const signal of ['SIGTERM', 'SIGINT']) {
    process.on(signal, () => {
      server.close(async () => {
        await pool.end();
        process.exit(0);
      });
    });
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
