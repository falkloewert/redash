# Regenerating factory/seed.sql

Only needed when the seed objects change or a Redash migration changes the seeded tables.

    docker compose -f docker-compose.factory.yml down -v
    docker compose -f docker-compose.factory.yml up -d --build --wait db redis migrate
    docker compose -f docker-compose.factory.yml run --rm -T -e PYTHONPATH=/app \
      -v ./factory/seed-gen:/seed-gen:ro migrate python /seed-gen/create_seed_objects.py
    docker compose -f docker-compose.factory.yml exec -T db pg_dump -U redash -d redash_factory \
      --data-only --column-inserts --exclude-table=alembic_version --no-owner > /tmp/dump.sql

Then keep the header of factory/seed.sql (database fence, TRUNCATE of every table but alembic_version) and
replace the INSERT and setval lines with the ones from the dump (timestamps as now()).
