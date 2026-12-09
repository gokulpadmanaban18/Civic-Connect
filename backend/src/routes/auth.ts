import { Router } from 'express';
import { z } from 'zod';
import { publicSupabase } from '../lib/supabase.js';
import { requireAuth } from '../middleware/auth.js';
import { loginSchema, registerSchema } from '../validators/schemas.js';

export const authRouter = Router();

authRouter.post('/register', async (req, res, next) => {
  try {
    const parsed = registerSchema.safeParse(req.body);
    if (!parsed.success) { res.status(400).json({ error: 'Invalid registration details.', details: z.treeifyError(parsed.error) }); return; }
    const { email, password, fullName, role } = parsed.data;
    const { data, error } = await publicSupabase.auth.signUp({
      email, password, options: { data: { full_name: fullName, role } },
    });
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.status(201).json({
      message: data.session ? 'Registration successful.' : 'Registration received. Confirm your email before signing in.',
      user: data.user ? { id: data.user.id, email: data.user.email } : null,
      session: data.session,
    });
  } catch (error) { next(error); }
});

authRouter.post('/login', async (req, res, next) => {
  try {
    const parsed = loginSchema.safeParse(req.body);
    if (!parsed.success) { res.status(400).json({ error: 'Invalid login details.', details: z.treeifyError(parsed.error) }); return; }
    const { data, error } = await publicSupabase.auth.signInWithPassword(parsed.data);
    if (error || !data.session) { res.status(401).json({ error: error?.message ?? 'Login failed.' }); return; }
    res.json({ user: { id: data.user.id, email: data.user.email }, session: data.session });
  } catch (error) { next(error); }
});

authRouter.get('/me', requireAuth, async (req, res, next) => {
  try {
    const { data, error } = await req.supabase!.from('profiles').select('id, full_name, phone, district_id, preferred_language, is_active, department_id, roles(name)').eq('id', req.user!.id).single();
    if (error) { res.status(404).json({ error: 'Profile not found.' }); return; }
    res.json({ user: { id: req.user!.id, email: req.user!.email }, profile: data, role: req.userRole });
  } catch (error) { next(error); }
});

// Sign-out is performed by the frontend Supabase client so it can clear its stored refresh token.
