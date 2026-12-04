-- Урок 19. Создание учебных таблиц и данных с нуля.
-- Выполнить целиком в SQL Editor НОВОГО учебного проекта Supabase.
-- Сам проект Supabase и аккаунты Auth создаются отдельно через панель.
-- Если одно из нужных имён уже занято, скрипт остановится без изменений.
-- Ничего не удаляет и не пересоздаёт. При ошибке выполните rollback;
-- перед следующей попыткой, затем исправьте указанную причину.
--
-- Порядок:
-- 1. Этот файл: четыре таблицы, данные и три представления.
-- 2. Создать аккаунты Лиса и Совы в Authentication → Users.
-- 3. Вставить их UUID в Подготовка_базы.sql и выполнить этот файл целиком.
-- 4. На уроке в Р3 добавить политику из Политика_чтения.sql.
begin;

do $$
declare
  object_name text;
begin
  if current_setting('server_version_num')::integer < 150000 then
    raise exception 'Нужен PostgreSQL 15 или новее для security_invoker.';
  end if;
  if to_regclass('auth.users') is null
     or not exists (select 1 from pg_roles where rolname = 'anon')
     or not exists (select 1 from pg_roles where rolname = 'authenticated') then
    raise exception 'Откройте SQL Editor учебного проекта Supabase: нужны Auth и роли anon/authenticated.';
  end if;
  foreach object_name in array array[
    'users', 'chats', 'chat_members', 'invitations',
    'invitation_details', 'chat_invitation_stats', 'user_chat_stats'
  ] loop
    if to_regclass(format('public.%I', object_name)) is not null then
      raise exception 'Объект public.% уже существует. Скрипт предназначен для пустой учебной базы; существующие данные не изменены.', object_name;
    end if;
  end loop;
end $$;

create table public.users (
  id integer primary key,
  nickname text not null,
  constraint users_nickname_not_empty check (nickname <> '')
);

create table public.chats (
  id integer primary key,
  name text not null,
  description text
);

create table public.chat_members (
  id integer primary key,
  user_id integer not null references public.users(id),
  chat_id integer not null references public.chats(id),
  joined_at timestamp not null,
  role text not null,
  unique (user_id, chat_id),
  constraint chat_members_role_check
    check (role in ('администратор', 'участник', 'модератор'))
);

create table public.invitations (
  id integer primary key,
  sender_id integer not null references public.users(id),
  recipient_id integer not null references public.users(id),
  chat_id integer not null references public.chats(id),
  sent_at timestamp not null,
  status text not null default 'ожидает'
    check (status in ('ожидает', 'принято', 'отклонено')),
  check (sender_id <> recipient_id)
);

insert into public.users (id, nickname) values
  (1, 'Лис'), (2, 'Сова'), (3, 'Кот'), (4, 'Волк');
insert into public.chats (id, name, description) values
  (10, 'Общий', 'Общение участников'), (11, 'Игры', null), (12, 'Новый чат', null);
insert into public.chat_members (id, user_id, chat_id, joined_at, role) values
  (1, 1, 10, '2026-11-01 12:00', 'администратор'),
  (2, 2, 11, '2026-11-01 13:00', 'администратор'),
  (3, 2, 10, '2026-11-21 12:05', 'модератор'),
  (4, 1, 11, '2026-11-21 13:10', 'участник');
insert into public.invitations (id, sender_id, recipient_id, chat_id, sent_at, status) values
  (1, 1, 2, 10, '2026-11-20 12:00', 'отклонено'),
  (2, 1, 2, 10, '2026-11-21 12:00', 'принято'),
  (3, 2, 1, 11, '2026-11-21 13:00', 'принято'),
  (4, 1, 3, 10, '2026-11-21 14:00', 'ожидает');

-- Основная практика: приглашение с получателем и названием чата.
create view public.invitation_details
with (security_invoker = true) as
select
  i.id as invitation_id,
  c.id as chat_id,
  c.name as chat_name,
  u.id as recipient_id,
  u.nickname as recipient_nickname,
  i.status
from public.invitations as i
join public.users as u on u.id = i.recipient_id
join public.chats as c on c.id = i.chat_id;

-- Домашка: все чаты, включая чаты без доступных приглашений.
create view public.chat_invitation_stats
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  count(i.id) as invitation_count
from public.chats as c
left join public.invitations as i on i.chat_id = c.id
group by c.id, c.name;

-- Повторение в начале занятия: число чатов у каждого персонажа.
create view public.user_chat_stats
with (security_invoker = true) as
select
  u.id as user_id,
  u.nickname,
  count(cm.id) as chat_count
from public.users as u
left join public.chat_members as cm on cm.user_id = u.id
group by u.id, u.nickname;

alter table public.users enable row level security;
alter table public.chats enable row level security;
alter table public.chat_members enable row level security;
alter table public.invitations enable row level security;

-- Для урока 19 клиентам нужно только чтение.
revoke all on public.users, public.chats, public.chat_members, public.invitations,
  public.invitation_details, public.chat_invitation_stats, public.user_chat_stats
  from public, anon, authenticated;
grant usage on schema public to anon, authenticated;
grant select on public.users, public.chats, public.chat_members, public.invitations,
  public.invitation_details, public.chat_invitation_stats, public.user_chat_stats
  to anon, authenticated;

create policy lesson19_users_read on public.users
  for select to anon, authenticated using (true);
create policy lesson19_chats_read on public.chats
  for select to anon, authenticated using (true);
create policy lesson19_members_read on public.chat_members
  for select to anon, authenticated using (true);

-- Политики invitations пока нет: через API приглашения не видны.
-- Владелец в SQL Editor видит все четыре исходные строки.
-- Привязка аккаунтов — Подготовка_базы.sql; правило получателя — этап Р3.
notify pgrst, 'reload schema';
commit;

select 'users' as table_name, count(*) as rows from public.users
union all select 'chats', count(*) from public.chats
union all select 'chat_members', count(*) from public.chat_members
union all select 'invitations', count(*) from public.invitations;
-- Ожидается: users — 4, chats — 3, chat_members — 4, invitations — 4.
