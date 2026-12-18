from sqlalchemy.engine import Engine


def apply_migrations(engine: Engine) -> None:
    """Apply additive SQLite column migrations without replacing existing rows."""
    additions = {
        "users": {
            "is_active": "BOOLEAN NOT NULL DEFAULT 1",
            "is_owner": "BOOLEAN NOT NULL DEFAULT 0",
        },
        "books": {
            "description": "TEXT",
        },
        "librarian_requests": {
            "applicant_note": "TEXT",
        },
    }

    with engine.begin() as connection:
        for table_name, columns in additions.items():
            existing_columns = {
                row[1]
                for row in connection.exec_driver_sql(
                    f'PRAGMA table_info("{table_name}")'
                ).fetchall()
            }
            if not existing_columns:
                raise RuntimeError(
                    f"Required table {table_name!r} is missing; "
                    "refusing to run migrations."
                )

            for column_name, definition in columns.items():
                if column_name not in existing_columns:
                    connection.exec_driver_sql(
                        f'ALTER TABLE "{table_name}" '
                        f'ADD COLUMN "{column_name}" {definition}'
                    )

        connection.exec_driver_sql(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS
            ux_borrowings_active_user_book
            ON borrowings (user_id, book_id)
            WHERE returned_date IS NULL
            """
        )
        connection.exec_driver_sql("DROP TABLE IF EXISTS email_verification_codes")
