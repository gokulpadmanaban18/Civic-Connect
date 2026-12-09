import { z } from 'zod';

export const registerSchema = z.object({
  email: z.email().max(254),
  password: z.string().min(8).max(72),
  fullName: z.string().trim().min(1).max(100),
  role: z.enum(['citizen', 'volunteer']).default('citizen'),
});
export const loginSchema = z.object({ email: z.email().max(254), password: z.string().min(1).max(72) });
export const profileUpdateSchema = z.object({
  full_name: z.string().trim().min(1).max(100).optional(),
  phone: z.string().regex(/^\+?[0-9]{10,15}$/).nullable().optional(),
  district_id: z.number().int().positive().nullable().optional(),
  preferred_language: z.enum(['en', 'ta']).optional(),
}).refine((v) => Object.keys(v).length > 0, 'Provide at least one profile field.');
export const problemSchema = z.object({
  category_id: z.coerce.number().int().positive(),
  district_id: z.coerce.number().int().positive(),
  taluk_id: z.coerce.number().int().positive().nullable().optional(),
  locality_id: z.coerce.number().int().positive().nullable().optional(),
  locality_text: z.string().trim().min(2).max(200),
  title: z.string().trim().min(5).max(150),
  description: z.string().trim().min(20).max(5000),
  notes: z.string().max(2000).nullable().optional(),
  latitude: z.coerce.number().min(8).max(13.7),
  longitude: z.coerce.number().min(76.1).max(80.5),
  observed_at: z.iso.datetime({ offset: true }),
});
export const positiveIdSchema = z.coerce.number().int().positive();
