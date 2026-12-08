WITH date_spine AS (
    SELECT CAST(date_col AS DATE) AS date_day
    FROM UNNEST(SEQUENCE(DATE '2020-01-01', DATE '2030-12-31', INTERVAL '1' DAY)) AS t(date_col)
)
SELECT
    date_day,
    CAST(EXTRACT(YEAR FROM date_day) AS INT) AS year,
    CAST(EXTRACT(QUARTER FROM date_day) AS INT) AS quarter,
    CAST(EXTRACT(MONTH FROM date_day) AS INT) AS month,
    date_format(date_day, '%M') AS month_name,
    CAST(EXTRACT(WEEK FROM date_day) AS INT) AS week_of_year,
    CAST(EXTRACT(DAY_OF_WEEK FROM date_day) AS INT) AS day_of_week,
    date_format(date_day, '%W') AS day_name,
    CASE
        WHEN EXTRACT(DAY_OF_WEEK FROM date_day) IN (6, 7) THEN TRUE
        ELSE FALSE
    END AS is_weekend
FROM date_spine