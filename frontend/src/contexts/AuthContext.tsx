import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { createClient, type Session } from '@supabase/supabase-js';
import { get, post, setAccessToken } from '../services/api';
type Profile = { id:string; full_name:string; phone?:string|null; district_id?:number|null; preferred_language?:'en'|'ta'; is_active:boolean; department_id?:number|null };
type User = { id:string; email:string };
type AuthValue = { user:User|null; profile:Profile|null; role:string|null; loading:boolean; login:(email:string,password:string)=>Promise<void>; register:(fullName:string,email:string,password:string,role:'citizen'|'volunteer')=>Promise<string>; logout:()=>Promise<void>; refresh:()=>Promise<void> };
const Ctx = createContext<AuthValue|null>(null);
const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
const supabase = url && key ? createClient(url,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}}) : null;
export function AuthProvider({children}:{children:React.ReactNode}) {
 const [session,setSession]=useState<Session|null>(null); const [user,setUser]=useState<User|null>(null); const [profile,setProfile]=useState<Profile|null>(null); const [role,setRole]=useState<string|null>(null); const [loading,setLoading]=useState(true);
 const loadProfile=async()=>{const r=await get<{user:User;profile:Profile;role:string}>('/auth/me');setUser(r.user);setProfile(r.profile);setRole(r.role)};
 useEffect(()=>{ if(!supabase){setLoading(false);return;} supabase.auth.getSession().then(async({data})=>{setSession(data.session);setAccessToken(data.session?.access_token??null);if(data.session){try{await loadProfile()}catch{await supabase.auth.signOut();setAccessToken(null)}}setLoading(false)}); const {data:{subscription}}=supabase.auth.onAuthStateChange((_event,s)=>{setSession(s);setAccessToken(s?.access_token??null)});return()=>subscription.unsubscribe();},[]);
 const login=async(email:string,password:string)=>{const r=await post<{session:Session}>('/auth/login',{email,password});if(!supabase)throw new Error('Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in frontend/.env');const {error}=await supabase.auth.setSession({access_token:r.session.access_token,refresh_token:r.session.refresh_token});if(error)throw error;setSession(r.session);setAccessToken(r.session.access_token);await loadProfile()};
 const register=async(fullName:string,email:string,password:string,role:'citizen'|'volunteer')=>{const r=await post<{message:string;session:Session|null}>('/auth/register',{fullName,email,password,role});if(r.session&&supabase){const {error}=await supabase.auth.setSession({access_token:r.session.access_token,refresh_token:r.session.refresh_token});if(error)throw error;setSession(r.session);setAccessToken(r.session.access_token);await loadProfile()}return r.message};
 const logout=async()=>{if(supabase)await supabase.auth.signOut();setSession(null);setAccessToken(null);setUser(null);setProfile(null);setRole(null)};
 const refresh=async()=>{if(session){setAccessToken(session.access_token);await loadProfile()}};
 const value=useMemo(()=>({user,profile,role,loading,login,register,logout,refresh}),[user,profile,role,loading,session]);
 return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}
export function useAuth(){const v=useContext(Ctx);if(!v)throw new Error('useAuth must be inside AuthProvider');return v}
