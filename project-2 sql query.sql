-- ==================================================
-- STEP 0: Disable Safe Updates
-- ==================================================
SET SQL_SAFE_UPDATES = 0;


-- ==================================================
-- STEP 1: Database Setup
-- ==================================================
CREATE DATABASE IF NOT EXISTS intersection;
USE intersection;

-- ==================================================
-- STEP 2: Create Tables
-- ==================================================
DROP TABLE IF EXISTS Public_Transport_Delay_Log;
CREATE TABLE Public_Transport_Delay_Log (
    route_id TEXT,
    intersection_id TEXT,
    bus_stop_id TEXT,
    scheduled_arrival_time TEXT,
    actual_arrival_time TEXT,
    delay_minutes REAL,
    delay_reason TEXT,
    log_date DATE
);

DROP TABLE IF EXISTS Signal_Timing_Config;
CREATE TABLE Signal_Timing_Config (
    intersection_id TEXT,
    signal_phase TEXT,
    duration_sec INTEGER,
    effective_start_time TEXT,
    effective_end_time TEXT
);

DROP TABLE IF EXISTS Traffic_Volume_Log;
CREATE TABLE Traffic_Volume_Log (
    intersection_id TEXT,
    zone_id TEXT,
    timestamp_utc TEXT,            -- raw first
    is_peak_hour BOOLEAN,
    vehicle_type TEXT,
    vehicle_count_total INTEGER,
    day_of_week VARCHAR(10),
    hour_of_day INT
);

-- ==================================================
-- STEP 3 + STEP 4: Load Data with Preprocessing
-- ==================================================

-- Public Transport Delay Log
LOAD DATA LOCAL INFILE 'Public_Transport_Delay_Log.csv'
INTO TABLE Public_Transport_Delay_Log
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(route_id, intersection_id, bus_stop_id, 
 @scheduled_arrival_time, @actual_arrival_time, 
 delay_minutes, delay_reason, @log_date)
SET scheduled_arrival_time = STR_TO_DATE(@scheduled_arrival_time, '%Y-%m-%d %H:%i:%s'),
    actual_arrival_time    = STR_TO_DATE(@actual_arrival_time, '%Y-%m-%d %H:%i:%s'),
    log_date               = STR_TO_DATE(@log_date, '%Y-%m-%d');

-- Signal Timing Config
LOAD DATA LOCAL INFILE 'Signal_Timing_Config.csv'
INTO TABLE Signal_Timing_Config
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(intersection_id, signal_phase, duration_sec, 
 @effective_start_time, @effective_end_time)
SET effective_start_time = STR_TO_DATE(@effective_start_time, '%Y-%m-%d %H:%i:%s'),
    effective_end_time   = STR_TO_DATE(@effective_end_time, '%Y-%m-%d %H:%i:%s');

-- Traffic Volume Log
LOAD DATA LOCAL INFILE 'Traffic_Volume_Log.csv'
INTO TABLE Traffic_Volume_Log
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\n'
IGNORE 1 ROWS
(intersection_id, zone_id, @timestamp_raw, is_peak_hour, 
 vehicle_type, vehicle_count_total, @day_dummy, @hour_dummy)
SET timestamp_utc = STR_TO_DATE(@timestamp_raw, '%Y-%m-%d %H:%i:%s'),
    day_of_week   = DAYNAME(STR_TO_DATE(@timestamp_raw, '%Y-%m-%d %H:%i:%s')),
    hour_of_day   = HOUR(STR_TO_DATE(@timestamp_raw, '%Y-%m-%d %H:%i:%s'));




-- ==================================================
-- STEP 5: SQL-BASED EDA & BUSINESS STATISTICS
-- ==================================================

-- ================================
-- 5.1 DATA QUALITY CHECKS
-- ================================
SELECT 'Public Transport Delay Log' AS table_name, COUNT(*) AS row_count FROM Public_Transport_Delay_Log
UNION ALL
SELECT 'Signal Timing Config', COUNT(*) FROM Signal_Timing_Config
UNION ALL
SELECT 'Traffic Volume Log', COUNT(*) FROM Traffic_Volume_Log;

-- Check missing values
SELECT 'Missing Values in Delay Log' AS check_name,
    SUM(CASE WHEN route_id IS NULL THEN 1 ELSE 0 END) AS missing_route_id,
    SUM(CASE WHEN intersection_id IS NULL THEN 1 ELSE 0 END) AS missing_intersection_id,
    SUM(CASE WHEN delay_minutes IS NULL THEN 1 ELSE 0 END) AS missing_delay,
    SUM(CASE WHEN delay_reason IS NULL THEN 1 ELSE 0 END) AS missing_reason
FROM Public_Transport_Delay_Log;

-- ================================
-- 5.2 UNIVARIATE ANALYSIS
-- ================================

-- Delay: Mean, Median, Mode
-- Mean
SELECT ROUND(AVG(delay_minutes),2) AS mean_delay
FROM Public_Transport_Delay_Log;

-- Median
-- Calculate median delay in MySQL
WITH ordered AS (
    SELECT d.delay_minutes,
           ROW_NUMBER() OVER (ORDER BY d.delay_minutes) AS row_num,
           COUNT(*) OVER () AS total_rows
    FROM Public_Transport_Delay_Log d
)
SELECT 
    ROUND(AVG(delay_minutes),2) AS median_delay
FROM ordered
WHERE row_num IN (FLOOR((total_rows + 1) / 2), CEIL((total_rows + 1) / 2));



-- Mode
SELECT delay_minutes AS mode_delay
FROM Public_Transport_Delay_Log
GROUP BY delay_minutes
ORDER BY COUNT(*) DESC
LIMIT 1;



-- Histogram-like bins for delay
SELECT 
    CONCAT(FLOOR(delay_minutes/5)*5, '-', FLOOR(delay_minutes/5)*5+4) AS delay_bin,
    COUNT(*) AS freq
FROM Public_Transport_Delay_Log
GROUP BY delay_bin
ORDER BY MIN(delay_minutes);

-- Vehicle counts descriptive stats
SELECT 
    vehicle_type,
    MIN(vehicle_count_total) AS min_count,
    MAX(vehicle_count_total) AS max_count,
    ROUND(AVG(vehicle_count_total),2) AS mean_count,
    ROUND(STDDEV(vehicle_count_total),2) AS stddev_count
FROM Traffic_Volume_Log
GROUP BY vehicle_type;

-- ================================
-- 5.3 BIVARIATE ANALYSIS
-- ================================

-- Delay by reason
SELECT delay_reason, ROUND(AVG(delay_minutes),2) AS avg_delay, COUNT(*) AS freq
FROM Public_Transport_Delay_Log
GROUP BY delay_reason
ORDER BY avg_delay DESC;

-- Peak vs non-peak traffic
SELECT is_peak_hour, ROUND(AVG(vehicle_count_total),0) AS avg_vehicle_count, COUNT(*) AS samples
FROM Traffic_Volume_Log
GROUP BY is_peak_hour;

-- Vehicle Type vs Peak Hour
SELECT vehicle_type,
    SUM(CASE WHEN is_peak_hour = 1 THEN vehicle_count_total ELSE 0 END) AS peak_total,
    SUM(CASE WHEN is_peak_hour = 0 THEN vehicle_count_total ELSE 0 END) AS offpeak_total
FROM Traffic_Volume_Log
GROUP BY vehicle_type;

-- ================================
-- 5.4 MULTIVARIATE ANALYSIS
-- ================================

-- Intersection + Hour + Traffic
SELECT intersection_id, hour_of_day, ROUND(AVG(vehicle_count_total),0) AS avg_count
FROM Traffic_Volume_Log
GROUP BY intersection_id, hour_of_day
ORDER BY avg_count DESC
LIMIT 10;

-- Intersection + Vehicle Type + Delay
SELECT d.intersection_id, t.vehicle_type,
       ROUND(AVG(d.delay_minutes),2) AS avg_delay,
       ROUND(AVG(t.vehicle_count_total),0) AS avg_traffic
FROM Public_Transport_Delay_Log d
JOIN Traffic_Volume_Log t ON d.intersection_id = t.intersection_id
GROUP BY d.intersection_id, t.vehicle_type
ORDER BY avg_delay DESC;

-- ================================
-- 5.5 CORRELATION
-- ================================

-- Overall correlation between delay and traffic
SELECT 
    (SUM((d.delay_minutes - stats.avg_delay) * (t.vehicle_count_total - stats.avg_traffic)) /
     (SQRT(SUM(POW(d.delay_minutes - stats.avg_delay, 2))) * 
      SQRT(SUM(POW(t.vehicle_count_total - stats.avg_traffic, 2))))) AS correlation_coefficient
FROM Public_Transport_Delay_Log d
JOIN Traffic_Volume_Log t 
    ON d.intersection_id = t.intersection_id
CROSS JOIN (
    SELECT 
        AVG(d.delay_minutes) AS avg_delay, 
        AVG(t.vehicle_count_total) AS avg_traffic
    FROM Public_Transport_Delay_Log d
    JOIN Traffic_Volume_Log t 
        ON d.intersection_id = t.intersection_id
) stats;




-- 5.2 Public Transport Delay Stats
SELECT 'Delay Summary' AS metric,
       MIN(delay_minutes) AS min_delay,
       MAX(delay_minutes) AS max_delay,
       ROUND(AVG(delay_minutes),2) AS avg_delay,
       ROUND(STDDEV(delay_minutes),2) AS std_delay
FROM Public_Transport_Delay_Log;

SELECT delay_reason, COUNT(*) AS cnt
FROM Public_Transport_Delay_Log
GROUP BY delay_reason
ORDER BY cnt DESC;

-- 5.3 Signal Timing Config Stats
SELECT signal_phase,
       MIN(duration_sec) AS min_dur,
       MAX(duration_sec) AS max_dur,
       ROUND(AVG(duration_sec),2) AS avg_dur,
       ROUND(STDDEV(duration_sec),2) AS stddev_dur
FROM Signal_Timing_Config
GROUP BY signal_phase;

-- 5.4 Traffic Volume Stats
SELECT vehicle_type,
       ROUND(AVG(vehicle_count_total),0) AS avg_count,
       MAX(vehicle_count_total) AS max_count,
       MIN(vehicle_count_total) AS min_count
FROM Traffic_Volume_Log
GROUP BY vehicle_type
ORDER BY avg_count DESC;

-- 5.5 Temporal Analysis
SELECT log_date, ROUND(AVG(delay_minutes),2) AS avg_daily_delay
FROM Public_Transport_Delay_Log
GROUP BY log_date
ORDER BY log_date;

SELECT hour_of_day, ROUND(AVG(vehicle_count_total),0) AS avg_count
FROM Traffic_Volume_Log
GROUP BY hour_of_day
ORDER BY hour_of_day;

SELECT is_peak_hour, ROUND(AVG(vehicle_count_total),0) AS avg_count
FROM Traffic_Volume_Log
GROUP BY is_peak_hour;

-- 5.6 Intersection-Level Insights
SELECT 'Busiest Intersection',
       CONCAT(intersection_id, ' (avg vehicles: ', ROUND(AVG(vehicle_count_total),0), ')') AS insight
FROM Traffic_Volume_Log
GROUP BY intersection_id
ORDER BY AVG(vehicle_count_total) DESC
LIMIT 1;

SELECT 'Intersection with Max Bus Delay',
       CONCAT(intersection_id, ' (avg delay: ', ROUND(AVG(delay_minutes),2), ' mins)') AS insight
FROM Public_Transport_Delay_Log
GROUP BY intersection_id
ORDER BY AVG(delay_minutes) DESC
LIMIT 1;

SELECT 'Most Delayed Route',
       CONCAT(route_id, ' (avg delay: ', ROUND(AVG(delay_minutes),2), ' mins)') AS insight
FROM Public_Transport_Delay_Log
GROUP BY route_id
ORDER BY AVG(delay_minutes) DESC
LIMIT 1;

-- 5.7 Delay vs Traffic Correlation (per intersection)
SELECT d.intersection_id,
       ROUND(AVG(d.delay_minutes),2) AS avg_delay,
       ROUND(AVG(t.vehicle_count_total),0) AS avg_traffic
FROM Public_Transport_Delay_Log d
JOIN Traffic_Volume_Log t ON d.intersection_id = t.intersection_id
GROUP BY d.intersection_id
ORDER BY avg_delay DESC;
