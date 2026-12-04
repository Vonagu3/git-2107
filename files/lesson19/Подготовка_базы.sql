-- Урок 19. Настройка доступа в выделенной учебной БД чатов.
-- Таблицы должны существовать: из занятий 17–18 либо Создать_базу_с_данными.sql.
-- ВНИМАНИЕ: меняет права четырёх учебных таблиц и известных VIEW.
-- Старые данные не удаляет; добавляет users.auth_user_id и две связи с Auth.
-- Повторный запуск возвращает НАЧАЛО урока: приглашения снова скрыты всем клиентам.
-- Вставьте UUID двух заранее созданных подтверждённых аккаунтов вместо двух меток.
-- Запускать целиком от владельца в SQL Editor, не из API.
begin;

do $$
begin
  if current_setting('server_version_num')::integer < 150000 then
    raise exception 'Нужен PostgreSQL 15 или новее.';
  end if;
  if to_regclass('auth.users') is null
     or to_regclass('public.users') is null
     or to_regclass('public.chats') is null
     or to_regclass('public.chat_members') is null
     or to_regclass('public.invitations') is null then
    raise exception 'Не найдены Auth или учебные таблицы. В новом проекте сначала выполните Создать_базу_с_данными.sql.';
  end if;
  if (select count(*) from public.users) <> 4
     or (select count(*) from public.chats) <> 3
     or (select count(*) from public.chat_members) <> 4
     or (select count(*) from public.invitations) <> 4 then
    raise exception 'Ожидаются 4 пользователя, 3 чата, 4 участия, 4 приглашения. Сверьте данные без автоматического сброса.';
  end if;
  if exists (
    select * from (values (1, 'Лис'), (2, 'Сова'), (3, 'Кот'), (4, 'Волк')) as e(id, nickname)
    except select id, nickname from public.users
  ) or exists (
    select * from (values (10, 'Общий'), (11, 'Игры'), (12, 'Новый чат')) as e(id, name)
    except select id, name from public.chats
  ) or exists (
    select * from (values
      (1, 1, 10, 'администратор'), (2, 2, 11, 'администратор'),
      (3, 2, 10, 'модератор'), (4, 1, 11, 'участник')
    ) as e(id, user_id, chat_id, role)
    except select id, user_id, chat_id, role from public.chat_members
  ) or exists (
    select * from (values
      (1, 1, 2, 10, 'отклонено'), (2, 1, 2, 10, 'принято'),
      (3, 2, 1, 11, 'принято'), (4, 1, 3, 10, 'ожидает')
    ) as e(id, sender_id, recipient_id, chat_id, status)
    except select id, sender_id, recipient_id, chat_id, status from public.invitations
  ) then
    raise exception 'Исходные значения отличаются от урока 18; сверьте их перед настройкой прав.';
  end if;
  if to_regclass('public.invitation_details') is null
     or to_regclass('public.chat_invitation_stats') is null then
    raise exception 'Нужны invitation_details и chat_invitation_stats из урока 18. Создайте их по прошлому уроку.';
  end if;
  -- Не перезаписываем неизвестные политики даже на учебных таблицах.
  if exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename in ('users', 'chats', 'chat_members', 'invitations')
      and policyname not in (
        'lesson17_users_select', 'lesson17_users_insert',
        'lesson17_users_update', 'lesson17_users_delete',
        'lesson17_chats_select', 'lesson17_members_select',
        'lesson17_invitations_select',
        'lesson19_users_read', 'lesson19_chats_read',
        'lesson19_members_read', 'lesson19_invitations_recipient'
      )
  ) then
    raise exception 'Найдены неизвестные политики. Проверьте, что это выделенная учебная база; изменения отменены.';
  end if;
end $$;

alter table public.users
  add column if not exists auth_user_id uuid;

do $$
declare
  lis_text text := 'LIS_AUTH_UUID';
  sova_text text := 'SOVA_AUTH_UUID';
  lis_id uuid;
  sova_id uuid;
begin
  if lis_text = 'LIS_' || 'AUTH_UUID' or sova_text = 'SOVA_' || 'AUTH_UUID' then
    raise exception 'Замените LIS_AUTH_UUID и SOVA_AUTH_UUID в начале этого блока на UUID аккаунтов из Authentication → Users.';
  end if;
  lis_id := lis_text::uuid;
  sova_id := sova_text::uuid;
  if lis_id = sova_id then
    raise exception 'Для Лиса и Совы нужны разные аккаунты.';
  end if;
  if (select count(*) from auth.users
      where id in (lis_id, sova_id) and email_confirmed_at is not null) <> 2 then
    raise exception 'Оба UUID должны принадлежать подтверждённым аккаунтам Auth этого проекта.';
  end if;
  if exists (
    select 1 from public.users
    where auth_user_id is not null
      and not ((id = 1 and auth_user_id = lis_id) or (id = 2 and auth_user_id = sova_id))
  ) then
    raise exception 'Уже есть другая привязка аккаунтов. Сверьте её вручную; автоматической перепривязки нет.';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.users'::regclass and conname = 'lesson19_users_auth_unique'
  ) then
    alter table public.users add constraint lesson19_users_auth_unique unique (auth_user_id);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.users'::regclass and conname = 'lesson19_users_auth_fk'
  ) then
    alter table public.users add constraint lesson19_users_auth_fk
      foreign key (auth_user_id) references auth.users(id) on delete set null;
  end if;
  update public.users set auth_user_id = lis_id where id = 1;
  update public.users set auth_user_id = sova_id where id = 2;
end $$;

-- Убираем старые разрешения на изменение users, включая возможные права на колонки.
do $$
declare
  table_name text;
  columns_sql text;
  pol record;
begin
  foreach table_name in array array['users', 'chats', 'chat_members', 'invitations'] loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on table public.%I from public, anon, authenticated', table_name);
    select string_agg(quote_ident(attname), ', ' order by attnum) into columns_sql
    from pg_attribute
    where attrelid = format('public.%I', table_name)::regclass
      and attnum > 0 and not attisdropped;
    execute format('revoke all (%s) on table public.%I from public, anon, authenticated',
      columns_sql, table_name);
    for pol in
      select policyname from pg_policies
      where schemaname = 'public' and tablename = table_name
    loop
      execute format('drop policy %I on public.%I', pol.policyname, table_name);
    end loop;
  end loop;
end $$;

grant usage on schema public to anon, authenticated;
grant select on public.users, public.chats, public.chat_members, public.invitations
  to anon, authenticated;

-- Три справочника остаются общими в ЭТОМ упражнении. Приглашения защищаем отдельно.
create policy lesson19_users_read on public.users
  for select to anon, authenticated using (true);
create policy lesson19_chats_read on public.chats
  for select to anon, authenticated using (true);
create policy lesson19_members_read on public.chat_members
  for select to anon, authenticated using (true);

-- Приглашения здесь остаются БЕЗ политики: через API будет [].
-- Политика получателя создаётся учениками в Р3.

do $$
declare
  view_name text;
  view_oid regclass;
  columns_sql text;
begin
  foreach view_name in array array[
    'chat_roster', 'chat_stats', 'active_chats', 'invitation_details',
    'chat_invitation_stats', 'frequent_invitation_chats',
    'user_chat_stats', 'chat_totals', 'chat_join_dates'
  ] loop
    view_oid := to_regclass(format('public.%I', view_name));
    if view_oid is null then
      continue; -- Бонусные представления могли не создавать.
    end if;
    if not exists (
      select 1 from pg_class
      where oid = view_oid and relkind = 'v'
        and coalesce(reloptions, array[]::text[]) @> array['security_invoker=true']
    ) then
      raise exception 'Представление % должно иметь security_invoker=true, как в уроке 18.', view_name;
    end if;
    execute format('revoke all on public.%I from public, anon, authenticated', view_name);
    select string_agg(quote_ident(attname), ', ' order by attnum) into columns_sql
    from pg_attribute where attrelid = view_oid and attnum > 0 and not attisdropped;
    execute format('revoke all (%s) on public.%I from public, anon, authenticated',
      columns_sql, view_name);
    execute format('grant select on public.%I to anon, authenticated', view_name);
  end loop;
end $$;

notify pgrst, 'reload schema';
commit;

select id, nickname, auth_user_id from public.users order by id;
-- Теперь выполнить Р1–Р2. Политика_чтения.sql — только на этапе Р3.
