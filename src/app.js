const express = require('express');

function createApp(pool) {
  const app = express();
  app.use(express.json());

  app.get('/healthz', async (req, res) => {
    try {
      await pool.query('SELECT 1');
      return res.json({ status: 'ok', uptime: process.uptime() });
    } catch (error) {
      return res.status(503).json({ status: 'degraded', error: error.message });
    }
  });

  app.get('/api/notes', async (req, res, next) => {
    try {
      const { rows } = await pool.query(
        'SELECT id, text, created_at FROM notes ORDER BY id',
      );
      return res.json(rows);
    } catch (error) {
      return next(error);
    }
  });

  app.post('/api/notes', async (req, res, next) => {
    const text = typeof req.body?.text === 'string' ? req.body.text.trim() : '';
    if (!text) {
      return res.status(400).json({ error: 'text is required' });
    }
    try {
      const { rows } = await pool.query(
        'INSERT INTO notes (text) VALUES ($1) RETURNING id, text, created_at',
        [text],
      );
      return res.status(201).json(rows[0]);
    } catch (error) {
      return next(error);
    }
  });

  app.get('/api/notes/:id', async (req, res, next) => {
    try {
      const { rows } = await pool.query(
        'SELECT id, text, created_at FROM notes WHERE id = $1',
        [Number(req.params.id)],
      );
      if (rows.length === 0) {
        return res.status(404).json({ error: 'not found' });
      }
      return res.json(rows[0]);
    } catch (error) {
      return next(error);
    }
  });

  app.delete('/api/notes/:id', async (req, res, next) => {
    try {
      const { rowCount } = await pool.query('DELETE FROM notes WHERE id = $1', [
        Number(req.params.id),
      ]);
      if (rowCount === 0) {
        return res.status(404).json({ error: 'not found' });
      }
      return res.status(204).end();
    } catch (error) {
      return next(error);
    }
  });

  app.use((req, res) => res.status(404).json({ error: 'not found' }));

  // eslint-disable-next-line no-unused-vars
  app.use((error, req, res, next) => {
    console.error(`request failed: ${error.message}`);
    return res.status(500).json({ error: 'database error' });
  });

  return app;
}

module.exports = { createApp };
