-- Преподавателю. После Подготовка_базы.sql и Политика_чтения.sql.
-- Выполнить целиком от владельца в SQL Editor.
-- Проверяет SQL-права и RLS, не заменяет вход и HTTP-проверку в Postman.
-- Имитирует контекст запросов Лиса/Совы только в этой транзакции.
-- Строки, политики и привязки не изменяет.
begin;
set transaction read only;

do $$
begin
  if (select count(*) from public.users) <> 4
     or (select count(*) from public.chats) <> 3
     or (select count(*) from public.chat_members) <> 4
     or (select count(*) from public.invitations) <> 4 then
    raise exception 'Количество исходных строк изменилось.';
  end if;
  if (select count(*) from public.users where id in (1, 2) and auth_user_id is not null) <> 2 then
    raise exception 'Не связаны аккаунты Лиса и Совы.';
  end if;
  if (select count(*) from pg_policies
      where schemaname = 'public' and tablename = 'invitations') <> 1
     or not exists (
       select 1 from pg_policies where schemaname = 'public' and tablename = 'invitations'
         and policyname = 'lesson19_invitations_recipient'
         and cmd = 'SELECT' and roles = array['authenticated']::name[]
     ) then
    raise exception 'Ожидается единственная политика чтения получателя; проверьте этап Р3.';
  end if;
end $$;

-- Лис: подготавливаем claims от владельца, затем переключаем роль.
select set_config('request.jwt.claim.sub',
  (select auth_user_id::text from public.users where id = 1), true);
select set_config('request.jwt.claims',
  json_build_object('sub', current_setting('request.jwt.claim.sub'), 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  if (select array_agg(id order by id) from public.invitations) is distinct from array[3]
     or (select array_agg(invitation_id order by invitation_id) from public.invitation_details)
        is distinct from array[3] then
    raise exception 'Лис должен видеть только приглашение 3 в таблице и VIEW.';
  end if;
  if exists (select 1 from public.invitations where recipient_id = 2)
     or exists (select 1 from public.invitation_details where invitation_id = 2) then
    raise exception 'Лис прочитал чужое приглашение.';
  end if;
  if (select array_agg(invitation_count order by chat_id) from public.chat_invitation_stats)
       is distinct from array[0, 1, 0]::bigint[] then
    raise exception 'Статистика Лиса должна быть 0, 1, 0.';
  end if;
  if has_table_privilege(current_user, 'public.users', 'INSERT,UPDATE,DELETE,TRUNCATE')
     or has_any_column_privilege(current_user, 'public.users', 'INSERT,UPDATE')
     or has_table_privilege(current_user, 'public.invitations', 'INSERT,UPDATE,DELETE,TRUNCATE')
     or has_any_column_privilege(current_user, 'public.invitations', 'INSERT,UPDATE') then
    raise exception 'У клиента сохранились лишние права изменения.';
  end if;
end $$;
reset role;

-- Сова.
select set_config('request.jwt.claim.sub',
  (select auth_user_id::text from public.users where id = 2), true);
select set_config('request.jwt.claims',
  json_build_object('sub', current_setting('request.jwt.claim.sub'), 'role', 'authenticated')::text, true);
set local role authenticated;
do $$
begin
  if (select array_agg(id order by id) from public.invitations) is distinct from array[1, 2]
     or (select array_agg(invitation_id order by invitation_id) from public.invitation_details)
        is distinct from array[1, 2] then
    raise exception 'Сова должна видеть только приглашения 1 и 2 в таблице и VIEW.';
  end if;
  if (select array_agg(id order by id) from public.invitations where status = 'принято')
       is distinct from array[2]
     or exists (select 1 from public.invitations where id = 4)
     or exists (select 1 from public.invitation_details where invitation_id = 3) then
    raise exception 'Фильтры Совы дали неожиданный результат.';
  end if;
  if (select array_agg(invitation_id order by invitation_id)
      from public.invitation_details where chat_id = 10) is distinct from array[1, 2]
     or (select array_agg(invitation_count order by chat_id) from public.chat_invitation_stats)
        is distinct from array[2, 0, 0]::bigint[] then
    raise exception 'Представления Совы дали неожиданный результат.';
  end if;
end $$;
reset role;

-- Нет пользовательского токена. Пустая строка sub соответствует отсутствию UUID.
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
do $$
begin
  if auth.uid() is not null then
    raise exception 'У анонимного запроса не должно быть UUID пользователя.';
  end if;
  if exists (select 1 from public.invitations)
     or exists (select 1 from public.invitation_details) then
    raise exception 'Без входа приглашения должны быть скрыты.';
  end if;
  if (select array_agg(invitation_count order by chat_id) from public.chat_invitation_stats)
       is distinct from array[0, 0, 0]::bigint[] then
    raise exception 'Без входа должны остаться три чата с нулевыми доступными приглашениями.';
  end if;
  if has_table_privilege(current_user, 'public.users', 'INSERT,UPDATE,DELETE,TRUNCATE')
     or has_any_column_privilege(current_user, 'public.users', 'INSERT,UPDATE') then
    raise exception 'У anon остались права изменения users из урока 17.';
  end if;
end $$;
reset role;

select 'SQL-проверка пройдена: Лис — 3; Сова — 1, 2; anon — пусто. Повторите HTTP-проверки в Postman.' as result;
commit;
