import express, { type ErrorRequestHandler } from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import { env } from './config/env.js';
import { healthRouter } from './routes/health.js';
import { authRouter } from './routes/auth.js';
import { profilesRouter } from './routes/profiles.js';
import { locationsRouter } from './routes/locations.js';
import { problemsRouter } from './routes/problems.js';
import { adminRouter } from './routes/admin.js';

export const app = express();
app.disable('x-powered-by');
app.use(helmet());
app.use(cors({ origin: env.CORS_ORIGIN.split(',').map((v) => v.trim()), methods: ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'], allowedHeaders: ['Content-Type', 'Authorization'] }));
app.use(express.json({ limit: '100kb' }));
app.use(rateLimit({ windowMs: 15 * 60 * 1000, limit: 300, standardHeaders: 'draft-8', legacyHeaders: false }));

app.use('/api/health', healthRouter);
app.use('/api/auth', authRouter);
app.use('/api/profiles', profilesRouter);
app.use('/api/locations', locationsRouter);
app.use('/api/problems', problemsRouter);
app.use('/api/admin', adminRouter);

app.use((_req, res) => { res.status(404).json({ error: 'Not found' }); });

const onError: ErrorRequestHandler = (err, _req, res, _next) => {
  if (err instanceof Error && err.name === 'MulterError') {
    res.status(400).json({ error: err.message });
    return;
  }
  console.error('Unhandled API error:', err instanceof Error ? err.message : 'Unknown error');
  const status = typeof err?.status === 'number' && err.status < 500 ? err.status : 500;
  res.status(status).json({ error: status === 500 ? 'Internal server error' : 'Bad request' });
};
app.use(onError);
