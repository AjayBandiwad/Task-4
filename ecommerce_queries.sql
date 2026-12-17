-- =====================================================================
-- TASK 3 : SQL FOR DATA ANALYSIS   |   Dataset 1 : E-COMMERCE
-- Tool   : SQLite (works in DB Browser for SQLite / sqlite3 CLI)
-- Tables : customers, products, orders, order_items
-- "Revenue" = quantity * unit_price of items in DELIVERED orders
-- =====================================================================

-- ### Q01 SELECT + WHERE + ORDER BY : expensive Electronics products
SELECT product_id, product_name, category, price
FROM products
WHERE category = 'Electronics' AND price > 2000
ORDER BY price DESC;

-- ### Q02 WHERE vs HAVING : customers with 4+ delivered orders
-- WHERE filters rows BEFORE grouping; HAVING filters groups AFTER aggregation.
SELECT customer_id, COUNT(*) AS delivered_orders
FROM orders
WHERE status = 'Delivered'
GROUP BY customer_id
HAVING COUNT(*) >= 4
ORDER BY delivered_orders DESC, customer_id
LIMIT 10;

-- ### Q03 GROUP BY + SUM / AVG : revenue by product category
SELECT p.category,
       COUNT(DISTINCT o.order_id)            AS orders,
       SUM(oi.quantity)                      AS units_sold,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS total_revenue,
       ROUND(AVG(oi.quantity * oi.unit_price), 2) AS avg_line_value
FROM order_items oi
INNER JOIN orders   o ON o.order_id   = oi.order_id
INNER JOIN products p ON p.product_id = oi.product_id
WHERE o.status = 'Delivered'
GROUP BY p.category
ORDER BY total_revenue DESC;

-- ### Q04 INNER JOIN : latest orders with customer name and order value
SELECT o.order_id, c.name AS customer, o.order_date, o.status,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS order_value
FROM orders o
INNER JOIN customers   c  ON c.customer_id = o.customer_id
INNER JOIN order_items oi ON oi.order_id   = o.order_id
GROUP BY o.order_id, c.name, o.order_date, o.status
ORDER BY o.order_date DESC, o.order_id DESC
LIMIT 10;

-- ### Q05 LEFT JOIN : customers who have never placed an order
SELECT c.customer_id, c.name, c.city, c.signup_date
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id;

-- ### Q06 RIGHT JOIN : products that were never sold
-- (RIGHT JOIN needs SQLite 3.39+ ; same result as products LEFT JOIN order_items)
SELECT p.product_id, p.product_name, p.category, p.price
FROM order_items oi
RIGHT JOIN products p ON p.product_id = oi.product_id
WHERE oi.item_id IS NULL;

-- ### Q07 Average Revenue Per User (ARPU)
-- ARPU = total revenue / number of users.  Shown for paying users and for all users.
SELECT ROUND(SUM(oi.quantity * oi.unit_price), 2)                                  AS total_revenue,
       COUNT(DISTINCT o.customer_id)                                               AS paying_customers,
       ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.customer_id), 2)  AS arpu_paying_users,
       ROUND(SUM(oi.quantity * oi.unit_price) / (SELECT COUNT(*) FROM customers), 2) AS arpu_all_users
FROM orders o
INNER JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status = 'Delivered';

-- ### Q08 Subquery in WHERE : customers who spent more than the average customer
SELECT c.customer_id, c.name, ROUND(t.total_spent, 2) AS total_spent
FROM customers c
INNER JOIN (
      SELECT o.customer_id, SUM(oi.quantity * oi.unit_price) AS total_spent
      FROM orders o
      INNER JOIN order_items oi ON oi.order_id = o.order_id
      WHERE o.status = 'Delivered'
      GROUP BY o.customer_id
) t ON t.customer_id = c.customer_id
WHERE t.total_spent > (
      SELECT AVG(s.total_spent)
      FROM (SELECT SUM(oi.quantity * oi.unit_price) AS total_spent
            FROM orders o
            INNER JOIN order_items oi ON oi.order_id = o.order_id
            WHERE o.status = 'Delivered'
            GROUP BY o.customer_id) s
)
ORDER BY t.total_spent DESC
LIMIT 10;

-- ### Q09 Correlated subquery : products priced above their category average
SELECT p.product_name, p.category, p.price,
       (SELECT ROUND(AVG(p2.price), 2) FROM products p2 WHERE p2.category = p.category) AS category_avg
FROM products p
WHERE p.price > (SELECT AVG(p2.price) FROM products p2 WHERE p2.category = p.category)
ORDER BY p.category, p.price DESC;

-- ### Q10 Monthly revenue trend (date functions + GROUP BY)
SELECT strftime('%Y-%m', o.order_date)               AS month,
       COUNT(DISTINCT o.order_id)                    AS orders,
       ROUND(SUM(oi.quantity * oi.unit_price), 2)    AS revenue
FROM orders o
INNER JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.status = 'Delivered'
GROUP BY month
ORDER BY month;

-- ### Q11 City-wise revenue with NULL handling (COALESCE)
SELECT COALESCE(c.city, 'Unknown') AS city,
       COUNT(DISTINCT c.customer_id) AS customers,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS revenue
FROM customers c
INNER JOIN orders o       ON o.customer_id = c.customer_id
INNER JOIN order_items oi ON oi.order_id   = o.order_id
WHERE o.status = 'Delivered'
GROUP BY COALESCE(c.city, 'Unknown')
ORDER BY revenue DESC;

-- ### Q12 NULL handling : COUNT(*) vs COUNT(column), IS NULL, IFNULL
-- COUNT(*) counts rows; COUNT(col) ignores NULLs; "= NULL" never works, use IS NULL.
SELECT COUNT(*)                                        AS total_customers,
       COUNT(phone)                                    AS with_phone,
       SUM(CASE WHEN phone IS NULL THEN 1 ELSE 0 END)  AS missing_phone,
       SUM(CASE WHEN city  IS NULL THEN 1 ELSE 0 END)  AS missing_city,
       IFNULL(MAX(city), 'n/a')                        AS sample_city
FROM customers;

-- ### Q13 CREATE VIEW : order totals (reusable for analysis)
CREATE VIEW v_order_totals AS
SELECT o.order_id, o.customer_id, o.order_date, o.status,
       SUM(oi.quantity)                           AS total_units,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS order_value
FROM orders o
INNER JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.customer_id, o.order_date, o.status;

-- ### Q14 Using the view : top 5 customers by delivered spend (CTE + view + JOIN)
WITH customer_spend AS (
    SELECT customer_id, COUNT(*) AS orders, SUM(order_value) AS total_spent
    FROM v_order_totals
    WHERE status = 'Delivered'
    GROUP BY customer_id
)
SELECT c.customer_id, c.name, COALESCE(c.city, 'Unknown') AS city,
       cs.orders, ROUND(cs.total_spent, 2) AS total_spent
FROM customer_spend cs
INNER JOIN customers c ON c.customer_id = cs.customer_id
ORDER BY cs.total_spent DESC
LIMIT 5;

-- ### Q15 Optimization BEFORE index : query plan shows a full table SCAN
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE customer_id = 42;

-- ### Q16 Create indexes on columns used in JOIN / WHERE
CREATE INDEX idx_orders_customer ON orders(customer_id);

-- ### Q17 Create index on order_items(order_id) as well
CREATE INDEX idx_items_order ON order_items(order_id);

-- ### Q18 Optimization AFTER index : plan now uses SEARCH ... USING INDEX
EXPLAIN QUERY PLAN
SELECT * FROM orders WHERE customer_id = 42;
