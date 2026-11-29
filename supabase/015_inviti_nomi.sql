-- Per la Maglia · 015 · i nomi dei tifosi che hai portato con «Chiama la curva»
-- Serve all'avviso «Marco è entrato nella tua curva!». Ognuno vede solo i propri invitati, col loro soprannome.
create or replace function public.my_referral_list() returns table (id uuid, nick text, at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.invitee, coalesce(nullif(p.nick, ''), 'Tifoso'), r.created_at
    from referrals r left join players p on p.id = r.invitee
   where r.inviter = auth.uid()
   order by r.created_at
$$;
revoke all on function public.my_referral_list() from public, anon;
grant execute on function public.my_referral_list() to authenticated;
