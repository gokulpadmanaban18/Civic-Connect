import { Router } from 'express';
import multer from 'multer';
import { randomUUID } from 'node:crypto';
import { allowRoles, requireAuth } from '../middleware/auth.js';
import { optionalAuth } from '../middleware/optionalAuth.js';
import { publicSupabase } from '../lib/supabase.js';
import { problemSchema } from '../validators/schemas.js';
import { z } from 'zod';

const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 5 * 1024 * 1024, files: 5 } });
export const problemsRouter = Router();

problemsRouter.get('/', optionalAuth, async (req, res, next) => {
  try {
    const page = Math.max(1, Number(req.query.page) || 1);
    const limit = Math.min(50, Math.max(1, Number(req.query.limit) || 20));
    const client = req.supabase ?? publicSupabase;
    let db = client.from('problems').select('id, title, description, category_id, district_id, taluk_id, locality_id, locality_text, latitude, longitude, observed_at, status, severity, support_count, created_at', { count: 'exact' });
    if (req.query.district_id) db = db.eq('district_id', Number(req.query.district_id));
    if (req.query.category_id) db = db.eq('category_id', Number(req.query.category_id));
    if (req.query.status) db = db.eq('status', String(req.query.status));
    if (req.query.severity) db = db.eq('severity', String(req.query.severity));
    const { data, error, count } = await db.order('created_at', { ascending: false }).range((page - 1) * limit, page * limit - 1);
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.json({ data, pagination: { page, limit, total: count ?? 0 } });
  } catch (error) { next(error); }
});

problemsRouter.get('/:id', optionalAuth, async (req, res, next) => {
  try {
    const client = req.supabase ?? publicSupabase;
    const { data, error } = await client.from('problems')
      .select('id, title, description, category_id, district_id, taluk_id, locality_id, locality_text, notes, latitude, longitude, observed_at, status, severity, support_count, created_at, updated_at, problem_images(id, storage_path, mime_type, size_bytes, created_at)')
      .eq('id', req.params.id).single();
    if (error || !data) { res.status(404).json({ error: 'Problem not found or not visible.' }); return; }
    const images = await Promise.all((data.problem_images ?? []).map(async (item: { id: string; storage_path: string; mime_type: string; size_bytes: number; created_at: string }) => {
      const { data: signed } = await client.storage.from('problem-evidence').createSignedUrl(item.storage_path, 600);
      return { id: item.id, mime_type: item.mime_type, size_bytes: item.size_bytes, created_at: item.created_at, signed_url: signed?.signedUrl ?? null };
    }));
    const { problem_images: _privateImagePaths, ...problem } = data;
    res.json({ data: { ...problem, images } });
  } catch (error) { next(error); }
});

problemsRouter.post('/', requireAuth, allowRoles('citizen', 'volunteer'), async (req, res, next) => {
  try {
    const parsed = problemSchema.safeParse(req.body);
    if (!parsed.success) { res.status(400).json({ error: 'Invalid problem report.', details: z.treeifyError(parsed.error) }); return; }
    const input = parsed.data;
    const [district, category] = await Promise.all([
      req.supabase!.from('districts').select('id').eq('id', input.district_id).maybeSingle(),
      req.supabase!.from('problem_categories').select('id').eq('id', input.category_id).eq('is_active', true).maybeSingle(),
    ]);
    if (district.error || !district.data) { res.status(400).json({ error: 'Selected district does not exist.' }); return; }
    if (category.error || !category.data) { res.status(400).json({ error: 'Selected problem category does not exist or is inactive.' }); return; }
    if (input.taluk_id !== undefined && input.taluk_id !== null) {
      const { data: taluk } = await req.supabase!.from('taluks').select('id').eq('id', input.taluk_id).eq('district_id', input.district_id).eq('is_active', true).maybeSingle();
      if (!taluk) { res.status(400).json({ error: 'Selected taluk does not belong to the selected district.' }); return; }
    }
    if (input.locality_id !== undefined && input.locality_id !== null) {
      let localityQuery = req.supabase!.from('localities').select('id').eq('id', input.locality_id).eq('district_id', input.district_id).eq('is_active', true);
      if (input.taluk_id !== undefined && input.taluk_id !== null) localityQuery = localityQuery.or(`taluk_id.eq.${input.taluk_id},taluk_id.is.null`);
      const { data: locality } = await localityQuery.maybeSingle();
      if (!locality) { res.status(400).json({ error: 'Selected locality does not match the selected district and taluk.' }); return; }
    }
    const { data, error } = await req.supabase!.from('problems').insert({ ...input, reporter_id: req.user!.id }).select('*').single();
    if (error) { res.status(400).json({ error: error.message }); return; }
    res.status(201).json({ message: 'Problem report submitted for verification.', data });
  } catch (error) { next(error); }
});

function validImage(file: Express.Multer.File): { mime: string; ext: string } | null {
  const b = file.buffer;
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return { mime: 'image/jpeg', ext: 'jpg' };
  if (b.length >= 8 && b.subarray(0, 8).equals(Buffer.from([137,80,78,71,13,10,26,10]))) return { mime: 'image/png', ext: 'png' };
  if (b.length >= 12 && b.toString('ascii', 0, 4) === 'RIFF' && b.toString('ascii', 8, 12) === 'WEBP') return { mime: 'image/webp', ext: 'webp' };
  return null;
}

problemsRouter.post('/:id/images', requireAuth, upload.array('images', 5), async (req, res, next) => {
  const uploadedPaths: string[] = [];
  try {
    const files = (req.files ?? []) as Express.Multer.File[];
    if (!files.length) { res.status(400).json({ error: 'Attach at least one image using the images field.' }); return; }
    const { data: problem, error: problemError } = await req.supabase!.from('problems').select('id, reporter_id, status').eq('id', req.params.id).single();
    if (problemError || !problem) { res.status(404).json({ error: 'Problem not found.' }); return; }
    if (problem.reporter_id !== req.user!.id || !['pending_verification', 'more_evidence_required'].includes(problem.status)) {
      res.status(403).json({ error: 'You can only upload evidence to your own report while it is awaiting verification.' }); return;
    }
    const detectedFiles = files.map((file) => ({ file, detected: validImage(file) }));
    const invalid = detectedFiles.find((entry) => !entry.detected);
    if (invalid) { res.status(400).json({ error: `Unsupported or invalid image file: ${invalid.file.originalname}` }); return; }
    const records = [];
    for (const { file, detected } of detectedFiles) {
      const safeDetected = detected!;
      const path = `${req.user!.id}/${req.params.id}/${randomUUID()}.${safeDetected.ext}`;
      const { error: storageError } = await req.supabase!.storage.from('problem-evidence').upload(path, file.buffer, { contentType: safeDetected.mime, upsert: false });
      if (storageError) throw new Error(storageError.message);
      uploadedPaths.push(path);
      records.push({ problem_id: req.params.id, uploaded_by: req.user!.id, storage_path: path, mime_type: safeDetected.mime, size_bytes: file.size });
    }
    const { data, error } = await req.supabase!.from('problem_images').insert(records).select('id, problem_id, storage_path, mime_type, size_bytes, created_at');
    if (error) throw new Error(error.message);
    res.status(201).json({ message: 'Evidence images uploaded.', data });
  } catch (error) {
    if (uploadedPaths.length) await req.supabase!.storage.from('problem-evidence').remove(uploadedPaths);
    next(error);
  }
});
