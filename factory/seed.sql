-- Factory sandbox seed: removes all Redash data and creates one organization with an admin, the warehouse
-- data source, query 1, a Slack destination and alert 1 subscribed to it (AGENTS.md, "Factory sandbox").
-- Run by the kit's seed-reset before each browser test; never point it at a real database.
-- Produced by factory/seed-gen (Redash's own models, then pg_dump --data-only); encrypted_options are
-- encrypted with the sandbox's dummy REDASH_SECRET_KEY.
DO $$
BEGIN
  IF current_database() <> 'redash_factory' THEN
    RAISE EXCEPTION 'factory seed refuses database %', current_database();
  END IF;
END $$;

-- Redash's migrations insert no reference rows: every table except alembic_version is user data.
TRUNCATE TABLE access_permissions, alert_subscriptions, alerts, api_keys, changes, dashboards, data_source_groups, data_sources, events, favorites, groups, notification_destinations, organizations, queries, query_results, query_snippets, users, visualizations, widgets RESTART IDENTITY CASCADE;

INSERT INTO public.organizations (id, name, slug, settings, updated_at, created_at) VALUES (1, 'Factory', 'default', '{}', now(), now());
INSERT INTO public.users (id, org_id, name, email, password_hash, groups, api_key, disabled_at, details, updated_at, created_at) VALUES (1, 1, 'Factory Admin', 'admin@factory.local', '$6$rounds=656000$oSyZ5j.awb2cdvhs$ISyH0QhVyYvVoY0gkOWG2u5IInwfLKnBCE1LmS4kPCTaex3oUnI7qyfYThk/OjtWPKwnnVfMKErg518m66pCQ1', '{1,2}', 'localdevonlyadminapikey00000000000000000', NULL, '{}', now(), now());
INSERT INTO public.data_sources (id, org_id, name, type, encrypted_options, queue_name, scheduled_queue_name, created_at) VALUES (1, 1, 'Warehouse', 'pg', '\x6741414141414272446a35755549654b7958524d736c4c665f5f6d6c55725657767448464f4f73626468417153434f384c51696b4a6c6166455377766b7a4152792d625a62785a50516a37316555527a464c6b4e5f37785a704c3163545073322d7a64714c69306d336365313775466e64354e7170797471557868766742706e637441783132507032514c7755765456444274376b775f734575645335395542474e4772442d36466a37706e48384951626c596b387935644e567a657a77657173494b552d596769726c5f3071694e49575343656342472d444939614b475a4b46673d3d', 'queries', 'scheduled_queries', now());
INSERT INTO public.queries (id, version, org_id, data_source_id, latest_query_data_id, name, description, query, query_hash, api_key, user_id, last_modified_by_id, is_archived, is_draft, schedule, schedule_failures, options, search_vector, tags, updated_at, created_at) VALUES (1, 1, 1, 1, NULL, 'Blocked queries', NULL, 'SELECT * FROM blocked_queries ORDER BY seconds_blocked DESC', '7ca4e812456032a077551824a3cc49b3', 'pnLOjiNyOrMTHJXdjiPo2jWctsvYm48oz11AXF6i', 1, 1, false, false, 'null', 0, '{}', '''1'':1B ''blocked'':2A,6,11 ''by'':9 ''desc'':12 ''from'':5 ''order'':8 ''queries'':3A,7 ''seconds'':10 ''select'':4', NULL, now(), now());
INSERT INTO public.alerts (id, name, query_id, user_id, options, state, last_triggered_at, rearm, updated_at, created_at) VALUES (1, 'Queries blocked over 10 s', 1, 1, '{"op": ">", "muted": false, "value": 10, "column": "seconds_blocked", "selector": "first", "custom_body": "Blocked queries: {{QUERY_RESULT_ROWS}}", "custom_subject": "{{ALERT_NAME}}: {{QUERY_RESULT_VALUE}} s"}', 'unknown', NULL, NULL, now(), now());
INSERT INTO public.notification_destinations (id, org_id, user_id, name, type, encrypted_options, created_at) VALUES (1, 1, 1, 'Slack #alerts', 'slack', '\x6741414141414272446a3575667765475963586b35793851437a47647a6f52457076644d65464e475a466f4931356651474d6a792d5150345067445a3455315f7669317768736b6362785a645151673531345435306c786d4c69676266503144414561344a536d534e4f4a6a7154486261534441695a4937636d70416e2d76644f6736346a45703752394e44646f4b7a7878705a72544f4b516e5263454c357973317737505937474336376d39593246675363457a58303d', now());
INSERT INTO public.alert_subscriptions (id, user_id, destination_id, alert_id, updated_at, created_at) VALUES (1, 1, 1, 1, now(), now());
INSERT INTO public.changes (id, object_id, object_version, user_id, change, created_at, object_type) VALUES (1, 1, 1, 1, '{"name": {"current": "Blocked queries", "previous": "Blocked queries"}, "tags": {"current": null, "previous": null}, "query": {"current": "SELECT * FROM blocked_queries ORDER BY seconds_blocked DESC", "previous": "SELECT * FROM blocked_queries ORDER BY seconds_blocked DESC"}, "org_id": {"current": 1, "previous": 1}, "api_key": {"current": "pnLOjiNyOrMTHJXdjiPo2jWctsvYm48oz11AXF6i", "previous": null}, "options": {"current": {}, "previous": {}}, "user_id": {"current": 1, "previous": 1}, "is_draft": {"current": false, "previous": false}, "schedule": {"current": null, "previous": null}, "query_hash": {"current": "7ca4e812456032a077551824a3cc49b3", "previous": null}, "description": {"current": null, "previous": null}, "is_archived": {"current": false, "previous": null}, "search_vector": {"current": null, "previous": null}, "data_source_id": {"current": 1, "previous": 1}, "schedule_failures": {"current": 0, "previous": null}, "last_modified_by_id": {"current": 1, "previous": 1}, "latest_query_data_id": {"current": null, "previous": null}}', now(), 'queries');
INSERT INTO public.groups (id, org_id, type, name, permissions, created_at) VALUES (1, 1, 'builtin', 'admin', '{admin,super_admin}', now());
INSERT INTO public.groups (id, org_id, type, name, permissions, created_at) VALUES (2, 1, 'builtin', 'default', '{create_dashboard,create_query,edit_dashboard,edit_query,view_query,view_source,execute_query,list_users,schedule_query,list_dashboards,list_alerts,list_data_sources}', now());
INSERT INTO public.data_source_groups (id, data_source_id, group_id, view_only) VALUES (1, 1, 2, false);
INSERT INTO public.visualizations (id, type, query_id, name, description, options, updated_at, created_at) VALUES (1, 'TABLE', 1, 'Table', '', '{}', now(), now());
SELECT pg_catalog.setval('public.access_permissions_id_seq', 1, false);
SELECT pg_catalog.setval('public.alert_subscriptions_id_seq', 1, true);
SELECT pg_catalog.setval('public.alerts_id_seq', 1, true);
SELECT pg_catalog.setval('public.api_keys_id_seq', 1, false);
SELECT pg_catalog.setval('public.changes_id_seq', 1, true);
SELECT pg_catalog.setval('public.dashboards_id_seq', 1, false);
SELECT pg_catalog.setval('public.data_source_groups_id_seq', 1, true);
SELECT pg_catalog.setval('public.data_sources_id_seq', 1, true);
SELECT pg_catalog.setval('public.events_id_seq', 1, false);
SELECT pg_catalog.setval('public.favorites_id_seq', 1, false);
SELECT pg_catalog.setval('public.groups_id_seq', 2, true);
SELECT pg_catalog.setval('public.notification_destinations_id_seq', 1, true);
SELECT pg_catalog.setval('public.organizations_id_seq', 1, true);
SELECT pg_catalog.setval('public.queries_id_seq', 1, true);
SELECT pg_catalog.setval('public.query_results_id_seq', 1, false);
SELECT pg_catalog.setval('public.query_snippets_id_seq', 1, false);
SELECT pg_catalog.setval('public.users_id_seq', 1, true);
SELECT pg_catalog.setval('public.visualizations_id_seq', 1, true);
SELECT pg_catalog.setval('public.widgets_id_seq', 1, false);
