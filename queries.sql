-- CarryBee technical assessment: SQLite 3.
-- Import the supplied workbooks as orders, customers, delivery_men, order_logs first.
-- Public dashboard substitutes Rider-ID aliases for source names.

DROP VIEW IF EXISTS v_order_facts;
CREATE VIEW v_order_facts AS
WITH exceptions AS (
    SELECT order_id,
        MAX(CASE WHEN lower(description) LIKE '%city change%' THEN 1 ELSE 0 END) AS city_change,
        MAX(CASE WHEN lower(description) LIKE '%customer unreachable%' THEN 1 ELSE 0 END) AS unreachable
    FROM order_logs
    GROUP BY order_id
), base AS (
    SELECT o.*,
        CAST(strftime('%s', order_delivery_date) AS INTEGER)
          - CAST(strftime('%s', order_pickup_date) AS INTEGER) AS aging_seconds,
        CASE WHEN pickup_city = delivery_city THEN 24 ELSE 48 END AS sla_hours,
        COALESCE(e.city_change, 0) AS city_change,
        COALESCE(e.unreachable, 0) AS unreachable
    FROM orders o LEFT JOIN exceptions e USING (order_id)
)
SELECT base.*,
    aging_seconds / 3600.0 AS aging_hours,
    CASE WHEN aging_seconds > sla_hours * 3600 THEN 1 ELSE 0 END AS sla_breached,
    MAX(0, aging_seconds / 3600.0 - sla_hours) AS excess_hours,
    CASE WHEN city_change = 1 AND unreachable = 1 THEN 'Both'
         WHEN city_change = 1 THEN 'City change'
         WHEN unreachable = 1 THEN 'Unreachable'
         ELSE 'No recorded hold' END AS exception_cohort
FROM base;

-- Q1A: Overall success rate: successfully delivered orders divided by all closed orders.
SELECT COUNT(*) AS total_orders,
       SUM(order_status = 'Delivery') AS delivered_orders,
       ROUND(100.0 * SUM(order_status = 'Delivery') / COUNT(*), 2)
           AS success_rate_pct
FROM v_order_facts;

-- Q1B: Daily average return ratio: arithmetic mean of closure-day return ratios, not the pooled return share.
-- A day is defined by closure date; each observed day has equal weight.
WITH daily AS (
    SELECT DATE(order_delivery_date) AS closure_day,
           1.0 * SUM(order_status = 'Return') / COUNT(*) AS return_ratio
    FROM orders
    GROUP BY DATE(order_delivery_date)
)
SELECT COUNT(*) AS observed_closure_days,
       ROUND(100.0 * AVG(return_ratio), 2) AS mean_daily_return_pct,
       (SELECT ROUND(100.0 * SUM(order_status = 'Return') /
                      COUNT(*), 2) FROM orders) AS pooled_return_pct
FROM daily;

-- Q1C: SLA breaches: elapsed pickup-to-closure exceeds 24 h for same-city or 48 h for outside-city.
-- Strictly greater than SLA; include every final status.
SELECT 'All orders' AS route_type, COUNT(*) AS total_orders,
       SUM(sla_breached) AS breaches,
       ROUND(100.0 * AVG(sla_breached), 2) AS breach_rate_pct
FROM v_order_facts
UNION ALL
SELECT CASE WHEN sla_hours = 24 THEN 'Same city' ELSE 'Outside city' END,
       COUNT(*), SUM(sla_breached), ROUND(100.0 * AVG(sla_breached), 2)
FROM v_order_facts
GROUP BY sla_hours;

-- Q2: Repeat recipients: more than one successful delivery in the historical seven-day window (open lower bound, closed upper bound). All-status sensitivity is provided.
-- "Received" means final Delivery; anchor to latest historical closure.
WITH ref AS (
    SELECT MAX(order_delivery_date) AS last_close FROM orders
), customer_counts AS (
    SELECT o.customer_id,
           SUM(o.order_status = 'Delivery') AS delivered,
           COUNT(*) AS all_closed
    FROM orders o CROSS JOIN ref
    WHERE o.order_delivery_date > DATETIME(ref.last_close, '-7 days')
      AND o.order_delivery_date <= ref.last_close
    GROUP BY o.customer_id
)
SELECT SUM(delivered > 1) AS repeat_delivered_customers,
       SUM(all_closed > 1) AS all_status_sensitivity
FROM customer_counts;

-- Q3: Distinct successful recipients whose final delivery city differs from their registered city. All-status sensitivity is provided.
-- Address is area, zone, city. Remove first two comma-separated fields.
WITH address_tail AS (
    SELECT id, SUBSTR(address, INSTR(address, ',') + 1) AS tail
    FROM customers
), registered AS (
    SELECT id, TRIM(SUBSTR(tail, INSTR(tail, ',') + 1)) AS registered_city
    FROM address_tail
)
SELECT COUNT(DISTINCT CASE WHEN o.order_status = 'Delivery'
                           THEN o.customer_id END) AS delivered_mismatch,
       COUNT(DISTINCT o.customer_id) AS all_status_sensitivity
FROM orders o JOIN registered r ON r.id = o.customer_id
WHERE o.delivery_city <> r.registered_city;

-- Q4: Top three delivery men within each final delivery city, based on count of successful deliveries. Stable tie-break by ascending ID.
-- Exactly 3 rows per city when available; break ties by ascending rider ID.
WITH volumes AS (
    SELECT delivery_city, delivery_man_id,
           COUNT(*) AS delivered_orders
    FROM orders
    WHERE order_status = 'Delivery'
    GROUP BY delivery_city, delivery_man_id
), ranked AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY delivery_city
        ORDER BY delivered_orders DESC, delivery_man_id ASC
    ) AS city_rank
    FROM volumes
)
SELECT delivery_city, city_rank, delivery_man_id, delivered_orders
FROM ranked
WHERE city_rank <= 3
ORDER BY delivery_city, city_rank;

-- Q5: Delivery men with tenure strictly greater than 30 calendar days and return ratio strictly greater than 20%. Public outputs replace source name with an ID-based alias.
-- Tenure uses calendar dates and the maximum closure date.
-- Return ratio denominator is all closed consignments handled by the rider.
WITH ref AS (
    SELECT DATE(MAX(order_delivery_date)) AS reference_day FROM orders
), rider_stats AS (
    SELECT delivery_man_id, COUNT(*) AS total_orders,
           SUM(order_status = 'Return') AS returned_orders
    FROM orders GROUP BY delivery_man_id
), scored AS (
    SELECT r.id AS delivery_man_id, r.name AS delivery_man_name,
           r.working_area,
           CAST(JULIANDAY(ref.reference_day) -
                JULIANDAY(DATE(r.joining_date)) AS INTEGER) AS tenure_days,
           s.total_orders, s.returned_orders,
           1.0 * s.returned_orders / s.total_orders AS return_ratio
    FROM rider_stats s
    JOIN delivery_men r ON r.id = s.delivery_man_id
    CROSS JOIN ref
)
SELECT delivery_man_id, delivery_man_name, working_area, tenure_days,
       total_orders, returned_orders, ROUND(100.0 * return_ratio, 2)
           AS return_ratio_pct
FROM scored
WHERE tenure_days > 30 AND return_ratio > 0.20
ORDER BY return_ratio DESC, total_orders DESC, delivery_man_id;

-- Q6: All unique City Change orders, latest event reason, final outcome, total aging and SLA flag. Count returned orders from the result.
-- Latest City Change event per order, deterministically tie-broken by log ID.
WITH city_events AS (
    SELECT order_id, TRIM(SUBSTR(description,
           INSTR(description, 'Reason:') + LENGTH('Reason:'))) AS city_change_reason,
           ROW_NUMBER() OVER (
               PARTITION BY order_id
               ORDER BY log_creation_time DESC, id DESC
           ) AS event_rank
    FROM order_logs
    WHERE LOWER(description) LIKE '%city change%'
)
SELECT f.order_id, e.city_change_reason,
       f.order_status AS final_status,
       ROUND(f.aging_hours, 2) AS aging_hours, f.sla_breached
FROM city_events e JOIN v_order_facts f USING (order_id)
WHERE e.event_rank = 1
ORDER BY f.order_id;

-- Q6 supporting count: distinct City Change orders and final returns.
SELECT COUNT(*) AS affected_orders,
       SUM(order_status = 'Return') AS returned_orders,
       ROUND(100.0 * AVG(order_status = 'Return'), 2) AS return_pct
FROM v_order_facts
WHERE city_change = 1;
