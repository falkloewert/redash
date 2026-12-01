-- Factory sandbox only: the "warehouse" database Redash queries (stands in for a customer's data source)
-- and its read-only login. Runs once when the db volume is created (postgres image init hook).
CREATE ROLE analyst LOGIN PASSWORD 'local_dev_only';
CREATE DATABASE warehouse;
\connect warehouse
-- Long-running queries as a monitoring view would list them (the use case of getredash/redash#7362).
CREATE TABLE blocked_queries (
  process_id integer PRIMARY KEY,
  database_name text NOT NULL,
  user_name text NOT NULL,
  query_info text NOT NULL,
  seconds_blocked integer NOT NULL
);
INSERT INTO blocked_queries VALUES
  (4711, 'sales', 'o''brien', 'UPDATE orders SET status = ''held'' WHERE team = ''R&D'' AND total < 100', 42);
GRANT CONNECT ON DATABASE warehouse TO analyst;
GRANT SELECT ON blocked_queries TO analyst;
