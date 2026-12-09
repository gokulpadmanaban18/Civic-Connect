import { Router } from 'express';
import { z } from 'zod';
import { allowRoles, requireAuth } from '../middleware/auth.js';

export const adminRouter = Router();
adminRouter.use(requireAuth, allowRoles('admin'));

const roleSchema = z.object({
  role: z.enum(['citizen', 'admin', 'department', 'volunteer']),
  department_id: z.number().int().positive().nullable().optional(),
}).superRefine((value, ctx) => {
  if (value.role === 'department' && !value.department_id) {
    ctx.addIssue({ code: 'custom', path: ['department_id'], message: 'department_id is required for department users.' });
  }
});

adminRouter.patch('/users/:id/role', async (req, res, next) => {
  try {
    const userId = z.uuid().safeParse(req.params.id);
    const body = roleSchema.safeParse(req.body);
    if (!userId.success || !body.success) {
      res.status(400).json({ error: 'Invalid user ID or role details.', details: body.success ? undefined : z.treeifyError(body.error) });
      return;
    }
    const { error } = await req.supabase!.rpc('admin_set_role', {
      p_user: userId.data,
      p_role: body.data.role,
      p_department: body.data.role === 'department' ? body.data.department_id! : null,
    });
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.json({ message: 'User role updated.' });
  } catch (error) { next(error); }
});

adminRouter.patch('/users/:id/active', async (req, res, next) => {
  try {
    const userId = z.uuid().safeParse(req.params.id);
    const body = z.object({ is_active: z.boolean() }).safeParse(req.body);
    if (!userId.success || !body.success) { res.status(400).json({ error: 'Provide a valid user ID and is_active boolean.' }); return; }
    const { error } = await req.supabase!.rpc('admin_set_active', { p_user: userId.data, p_active: body.data.is_active });
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.json({ message: body.data.is_active ? 'User account activated.' : 'User account deactivated.' });
  } catch (error) { next(error); }
});
