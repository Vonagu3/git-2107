-- Урок 18. Преподавателю: открывать блоки после попытки учеников.
-- Предварительно выполнить Проверка_базы.sql в учебном проекте урока 17.
-- Файл создаёт/обновляет только девять перечисленных учебных представлений.
-- Исходные таблицы и строки сохраняются. Все представления читаются ролью anon.
-- Р1 выполняется в SQL Editor. Блоки представлений выполняются отдельно,
-- после создания повторяем соответствующий GET в Postman.

-- Р1. Соединяем исходные таблицы; представление создавать не требуется.
select
  cm.id as membership_id,
  u.id as user_id,
  u.nickname,
  c.id as chat_id,
  c.name as chat_name,
  cm.role
from public.chat_members as cm
join public.users as u on u.id = cm.user_id
join public.chats as c on c.id = cm.chat_id
order by cm.id;

-- Р2. Список участий с никами и названиями чатов.
create or replace view public.chat_roster
with (security_invoker = true) as
select
  cm.id as membership_id,
  u.id as user_id,
  u.nickname,
  c.id as chat_id,
  c.name as chat_name,
  cm.role
from public.chat_members as cm
join public.users as u on u.id = cm.user_id
join public.chats as c on c.id = cm.chat_id;

revoke all on public.chat_roster from public, anon, authenticated;
grant select on public.chat_roster to anon;
notify pgrst, 'reload schema';

-- С2. Включаем чаты без участников. COUNT(cm.id), а не COUNT(*).
create or replace view public.chat_stats
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  count(cm.id) as member_count
from public.chats as c
left join public.chat_members as cm on cm.chat_id = c.id
group by c.id, c.name;

revoke all on public.chat_stats from public, anon, authenticated;
grant select on public.chat_stats to anon;
notify pgrst, 'reload schema';

-- Ф1. Условие HAVING входит в определение представления.
create or replace view public.active_chats
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  count(cm.id) as member_count
from public.chats as c
left join public.chat_members as cm on cm.chat_id = c.id
group by c.id, c.name
having count(cm.id) >= 2;

revoke all on public.active_chats from public, anon, authenticated;
grant select on public.active_chats to anon;
notify pgrst, 'reload schema';

-- СР1. Самостоятельная практика: приглашение, получатель и чат.
create or replace view public.invitation_details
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

revoke all on public.invitation_details from public, anon, authenticated;
grant select on public.invitation_details to anon;
notify pgrst, 'reload schema';

-- СР2. Каждое приглашение считаем отдельно; пустые чаты сохраняем.
create or replace view public.chat_invitation_stats
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  count(i.id) as invitation_count
from public.chats as c
left join public.invitations as i on i.chat_id = c.id
group by c.id, c.name;

revoke all on public.chat_invitation_stats from public, anon, authenticated;
grant select on public.chat_invitation_stats to anon;
notify pgrst, 'reload schema';

-- СР3. Отбор групп входит в определение представления.
create or replace view public.frequent_invitation_chats
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  count(i.id) as invitation_count
from public.chats as c
left join public.invitations as i on i.chat_id = c.id
group by c.id, c.name
having count(i.id) >= 2;

revoke all on public.frequent_invitation_chats from public, anon, authenticated;
grant select on public.frequent_invitation_chats to anon;
notify pgrst, 'reload schema';

-- Д1. Домашка: пользователи, включая тех, кто не состоит ни в одном чате.
create or replace view public.user_chat_stats
with (security_invoker = true) as
select
  u.id as user_id,
  u.nickname,
  count(cm.id) as chat_count
from public.users as u
left join public.chat_members as cm on cm.user_id = u.id
group by u.id, u.nickname;

revoke all on public.user_chat_stats from public, anon, authenticated;
grant select on public.user_chat_stats to anon;
notify pgrst, 'reload schema';

-- Б1. Бонус: агрегаты по результату другого представления.
-- Четыре участия относятся к двум людям, состоящим в двух чатах каждый.
create or replace view public.chat_totals
with (security_invoker = true) as
select
  sum(member_count) as total_memberships,
  round(avg(member_count), 2) as average_members,
  min(member_count) as smallest_chat,
  max(member_count) as largest_chat
from public.chat_stats;

revoke all on public.chat_totals from public, anon, authenticated;
grant select on public.chat_totals to anon;
notify pgrst, 'reload schema';

-- Б2. Бонус: агрегаты по времени вступления.
create or replace view public.chat_join_dates
with (security_invoker = true) as
select
  c.id as chat_id,
  c.name as chat_name,
  min(cm.joined_at) as first_joined_at,
  max(cm.joined_at) as last_joined_at
from public.chats as c
left join public.chat_members as cm on cm.chat_id = c.id
group by c.id, c.name;

revoke all on public.chat_join_dates from public, anon, authenticated;
grant select on public.chat_join_dates to anon;
notify pgrst, 'reload schema';
