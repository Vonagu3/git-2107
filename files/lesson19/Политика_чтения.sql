-- Урок 19, Р3. Выполнить целиком ПОСЛЕ Подготовка_базы.sql.
-- Применяем во время общего разбора, после опыта «вошли, но строк ещё нет».
begin;

drop policy if exists lesson19_invitations_recipient on public.invitations;
create policy lesson19_invitations_recipient
on public.invitations
for select
to authenticated
using (
  recipient_id = (
    select u.id
    from public.users as u
    where u.auth_user_id = (select auth.uid())
  )
);

commit;
