import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { profileUpdateSchema } from '../validators/schemas.js';
import { z } from 'zod';

export const profilesRouter = Router();
profilesRouter.use(requireAuth);

profilesRouter.get('/me', async (req, res, next) => {
  try {
    const { data, error } = await req.supabase!.from('profiles')
      .select('id, full_name, phone, district_id, preferred_language, is_active, department_id, created_at, updated_at, roles(name)')
      .eq('id', req.user!.id).single();
    if (error) { res.status(404).json({ error: 'Profile not found.' }); return; }
    res.json({ profile: data, role: req.userRole });
  } catch (error) { next(error); }
});

profilesRouter.patch('/me', async (req, res, next) => {
  try {
    const parsed = profileUpdateSchema.safeParse(req.body);
    if (!parsed.success) { res.status(400).json({ error: 'Invalid profile data.', details: z.treeifyError(parsed.error) }); return; }
    const { data, error } = await req.supabase!.from('profiles').update(parsed.data)
      .eq('id', req.user!.id)
      .select('id, full_name, phone, district_id, preferred_language, is_active, department_id, updated_at').single();
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.json({ profile: data });
  } catch (error) { next(error); }
});
