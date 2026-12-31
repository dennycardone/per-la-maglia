-- German swear words in the server's filter (same list as BAD and BAD_JOINED in index.html); "dick" and "wank" only as whole words: in German they are inside ordinary ones (dicke, schwanken)
create or replace function public.bad_text(t text) returns boolean
language sql immutable set search_path = public, pg_catalog as $$
  with n as (select translate(lower(coalesce(t, '')), '0134578@$€!|', 'oieastbaseii') as s)
  select s ~ '(cazz|minchi|vaffanc|stronz|puttan|troi[ae]|merd|(^|[^c])coglion|bastard|froci|ricchion|(^|[^a-z])negr[oi]|zoccol|porcodi|porcamadon|diocan|dioporc|culatton|bocchin|pompin|fott|incul|mignott|baldracc|fuck|shit|bitch|(^|[^s])cunt|(^|[^a-z])dick(s|head)?([^a-z]|$)|pussy|asshole|nigg|faggot|whore|slut|motherf|(^|[^a-z])wank(er|ing|s)?([^a-z]|$)|twat|retard|arsehole|bollock|cocksuck|tosser|(^|[^a-z])(prick|paki)s?([^a-z]|$)|(^|[^a-z])(arsch|ärsch|hure|nutte|neger|kack|spast|titten|mongo([^a-z]|$))|leckmich|arschl|schei(ß|ss)|fick(e|t|d|$|[^a-z])|wichs(er|en|t)|fotze|schlampe|schwuchtel|kanake|mi(ß|ss)geburt|pimmel|schwanzl|judensau|hitler|sieg ?heil|vergast)'
      or regexp_replace(s, '[^a-z]', '', 'g') ~ '(cazz|minchi|vaffanc|puttan|stronz|fuck|nigg|froci|diocan|porcodi|dioporc|merda|(^|[^c])coglion|arschl|scheiss|hurensohn|wichser|fotze|schwuchtel|hitler|siegheil)'
  from n
$$;
