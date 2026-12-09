import type { RequestHandler } from 'express';
import { publicSupabase, userSupabase } from '../lib/supabase.js';

export const requireAuth: RequestHandler = async (req, res, next) => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) {
    res.status(401).json({ error: 'Authentication required. Provide a Bearer access token.' });
    return;
  }
  const token = header.slice(7).trim();
  if (!token) {
    res.status(401).json({ error: 'Missing access token.' });
    return;
  }
  try {
    const { data, error } = await publicSupabase.auth.getUser(token);
    if (error || !data.user) {
      res.status(401).json({ error: 'Invalid or expired access token.' });
      return;
    }
    const scoped = userSupabase(token);
    const { data: profile, error: profileError } = await scoped
      .from('profiles').select('is_active, roles(name)').eq('id', data.user.id).maybeSingle();
    if (profileError || !profile || !profile.is_active) {
      res.status(403).json({ error: 'Account is inactive or profile is unavailable.' });
      return;
    }
    const roleValue = profile.roles as unknown as { name?: string } | { name?: string }[] | null;
    const role = Array.isArray(roleValue) ? roleValue[0]?.name : roleValue?.name;
    if (!role || !['citizen', 'admin', 'department', 'volunteer'].includes(role)) {
      res.status(403).json({ error: 'Account role is invalid.' });
      return;
    }
    req.user = data.user;
    req.accessToken = token;
    req.supabase = scoped;
    req.userRole = role as Express.Request['userRole'];
    next();
  } catch {
    res.status(401).json({ error: 'Unable to validate access token.' });
  }
};

export function allowRoles(...roles: NonNullable<Express.Request['userRole']>[]): RequestHandler {
  return (req, res, next) => {
    if (!req.user || !req.userRole) {
      res.status(401).json({ error: 'Authentication required.' });
      return;
    }
    if (!roles.includes(req.userRole)) {
      res.status(403).json({ error: 'You do not have permission to perform this action.' });
      return;
    }
    next();
  };
}
