"""Creates the factory seed objects through Redash's own models on an empty, freshly migrated database.

Used once to produce factory/seed.sql (see factory/seed-gen/README.md); not run in the sandbox.
"""

from redash import models
from redash.app import create_app
from redash.utils.configuration import ConfigurationContainer

app = create_app()
with app.app_context():
    db = models.db
    org = models.Organization(name="Factory", slug="default", settings={})
    admin = models.Group(
        name="admin", permissions=models.Group.ADMIN_PERMISSIONS, org=org, type=models.Group.BUILTIN_GROUP
    )
    default = models.Group(
        name="default", permissions=models.Group.DEFAULT_PERMISSIONS, org=org, type=models.Group.BUILTIN_GROUP
    )
    db.session.add_all([org, admin, default])
    db.session.commit()

    user = models.User(org=org, email="admin@factory.local", name="Factory Admin", group_ids=[admin.id, default.id])
    user.hash_password("local-dev-only")
    user.api_key = "localdevonlyadminapikey00000000000000000"
    db.session.add(user)
    db.session.commit()

    options = ConfigurationContainer(
        {"host": "db", "port": 5432, "user": "analyst", "password": "local_dev_only", "dbname": "warehouse"},
        __import__(
            "redash.query_runner", fromlist=["get_configuration_schema_for_query_runner_type"]
        ).get_configuration_schema_for_query_runner_type("pg"),
    )
    ds = models.DataSource.create_with_group(org=org, name="Warehouse", type="pg", options=options)
    db.session.commit()

    query = models.Query.create(
        org=org,
        user=user,
        data_source=ds,
        name="Blocked queries",
        query_text="SELECT * FROM blocked_queries ORDER BY seconds_blocked DESC",
        is_draft=False,
        schedule=None,
        options={},
    )
    db.session.add(query)
    db.session.commit()

    dest = models.NotificationDestination(
        org=org,
        user=user,
        name="Slack #alerts",
        type="slack",
        options=ConfigurationContainer(
            {"url": "http://slack-mock:8080/services/T000/B000/local-dev-only"},
            __import__(
                "redash.destinations", fromlist=["get_configuration_schema_for_destination_type"]
            ).get_configuration_schema_for_destination_type("slack"),
        ),
    )
    db.session.add(dest)
    db.session.commit()

    alert = models.Alert(
        name="Queries blocked over 10 s",
        query_rel=query,
        user=user,
        rearm=None,
        options={
            "column": "seconds_blocked",
            "op": ">",
            "value": 10,
            "selector": "first",
            "muted": False,
            "custom_subject": "{{ALERT_NAME}}: {{QUERY_RESULT_VALUE}} s",
            "custom_body": "Blocked queries: {{QUERY_RESULT_ROWS}}",
        },
    )
    db.session.add(alert)
    db.session.commit()
    db.session.add(models.AlertSubscription(user=user, destination=dest, alert=alert))
    db.session.commit()
    print("seed objects:", org.id, user.id, ds.id, query.id, dest.id, alert.id)
