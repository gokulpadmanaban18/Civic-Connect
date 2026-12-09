import type { RequestHandler } from 'express';
import { publicSupabase, userSupabase } from '../lib/supabase.js';

export const optionalAuth: RequestHandler = async (req, _res, next) => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) { next(); return; }
  const token = header.slice(7).trim();
  if (!token) { next(); return; }
  try {
    const { data, error } = await publicSupabase.auth.getUser(token);
    if (error || !data.user) { next(); return; }
    req.user = data.user;
    req.accessToken = token;
    req.supabase = userSupabase(token);
    next();
  } catch { next(); }
};
