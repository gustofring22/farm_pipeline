CREATE OR REPLACE FUNCTION marts.setting_num(p_name text, p_default numeric)
RETURNS numeric
LANGUAGE sql STABLE AS $$
    SELECT COALESCE(
        (SELECT trim(value)::numeric
         FROM staging.settings
         WHERE setting = p_name
           AND pg_input_is_valid(trim(value), 'numeric')
         LIMIT 1),
        p_default)
$$;

CREATE OR REPLACE FUNCTION marts.setting_date(p_name text)
RETURNS date
LANGUAGE sql STABLE AS $$
    SELECT (SELECT trim(value)::date
            FROM staging.settings
            WHERE setting = p_name
              AND pg_input_is_valid(trim(value), 'date')
            LIMIT 1)
$$;

CREATE OR REPLACE VIEW marts.as_of AS
SELECT
    c.today                                                   AS today_nairobi,
    COALESCE(marts.setting_date('As_Of_Override'),
             (SELECT MAX(entry_date)
              FROM staging.daily_production
              WHERE entry_date <= c.today))                   AS as_of_date
FROM (
    SELECT COALESCE(marts.setting_date('As_Of_Override'),
                    (now() AT TIME ZONE 'Africa/Nairobi')::date) AS today
) c;
