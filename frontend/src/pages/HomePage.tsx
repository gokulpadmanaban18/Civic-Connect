import { useEffect, useState } from 'react';
import { get as apiGet } from '../services/api';

export function HomePage() {
  const [state, setState] = useState<'checking' | 'connected' | 'unreachable'>('checking');

  useEffect(() => {
    apiGet<{ status: string }>('/health')
      .then(() => setState('connected'))
      .catch(() => setState('unreachable'));
  }, []);

  return (
    <main className="mx-auto max-w-xl p-6">
      <h1 className="text-3xl font-bold text-primary">Tamil Nadu CivicConnect</h1>
      <p className="mt-4 rounded-xl bg-white p-4 shadow">
        Backend API: <span className="font-semibold text-secondary">{state}</span>
      </p>
    </main>
  );
}
