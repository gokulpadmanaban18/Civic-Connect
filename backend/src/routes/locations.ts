import { Router } from 'express';
import { z } from 'zod';
import { publicSupabase } from '../lib/supabase.js';

export const locationsRouter = Router();
const idQuery = z.coerce.number().int().positive();

locationsRouter.get('/districts', async (_req, res, next) => {
  try {
    const { data, error } = await publicSupabase.from('districts').select('id, lgd_code, name_en, name_ta, aliases').order('name_en');
    if (error) { res.status(500).json({ error: 'Unable to load districts.' }); return; }
    res.json({ data });
  } catch (error) { next(error); }
});

locationsRouter.get('/taluks', async (req, res, next) => {
  try {
    const parsed = idQuery.safeParse(req.query.district_id);
    if (!parsed.success) { res.status(400).json({ error: 'A valid district_id is required.' }); return; }
    const { data, error } = await publicSupabase.from('taluks').select('id, district_id, lgd_code, name_en, name_ta, is_active').eq('district_id', parsed.data).eq('is_active', true).order('name_en');
    if (error) { res.status(500).json({ error: 'Unable to load taluks.' }); return; }
    res.json({ data });
  } catch (error) { next(error); }
});

locationsRouter.get('/localities', async (req, res, next) => {
  try {
    const district = idQuery.safeParse(req.query.district_id);
    if (!district.success) { res.status(400).json({ error: 'A valid district_id is required.' }); return; }
    let talukId: number | undefined;
    if (req.query.taluk_id !== undefined) {
      const taluk = idQuery.safeParse(req.query.taluk_id);
      if (!taluk.success) { res.status(400).json({ error: 'Invalid taluk_id.' }); return; }
      talukId = taluk.data;
    }
    const base = () => {
      let query = publicSupabase.from('localities').select('id, district_id, taluk_id, parent_id, type, lgd_code, name_en, name_ta').eq('district_id', district.data).eq('is_active', true).order('name_en').limit(1000);
      if (talukId !== undefined) query = query.eq('taluk_id', talukId);
      return query;
    };
    const search = typeof req.query.search === 'string' ? req.query.search.trim().slice(0, 80) : '';
    if (search) {
      const [english, tamil] = await Promise.all([
        base().ilike('name_en', `%${search}%`),
        base().ilike('name_ta', `%${search}%`),
      ]);
      if (english.error || tamil.error) { res.status(500).json({ error: 'Unable to search localities.' }); return; }
      const unique = new Map([...(english.data ?? []), ...(tamil.data ?? [])].map((row) => [row.id, row]));
      res.json({ data: [...unique.values()].sort((a, b) => a.name_en.localeCompare(b.name_en)) });
      return;
    }
    const { data, error } = await base();
    if (error) { res.status(500).json({ error: 'Unable to load localities.' }); return; }
    res.json({ data });
  } catch (error) { next(error); }
});

locationsRouter.get('/categories', async (_req, res, next) => {
  try {
    const { data, error } = await publicSupabase.from('problem_categories').select('id, slug, name_en, name_ta').eq('is_active', true).order('id');
    if (error) { res.status(500).json({ error: 'Unable to load problem categories.' }); return; }
    res.json({ data });
  } catch (error) { next(error); }
});
