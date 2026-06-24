-- ============================================================
--   AMAZON SALES ANALYTICS SQL PROJECT
--   Dataset : Amazon India Product & Review Data (1,465 rows)
--   Skills  : Schema Design · Data Cleaning · Window Functions
--             CTEs · Aggregations · Business KPIs · Rankings
--   Level   : Data Analyst – Top Company Interview Standard
-- ============================================================


-- ============================================================
-- SECTION 1 : SCHEMA & TABLE CREATION
-- ============================================================

-- Drop tables if re-running
DROP TABLE IF EXISTS reviews;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS categories;

-- Master category table (normalised)
CREATE TABLE categories (
    category_id     SERIAL PRIMARY KEY,
    main_category   VARCHAR(100) NOT NULL,
    sub_category    VARCHAR(200),
    full_path       TEXT
);

-- Core product table
CREATE TABLE products (
    product_id          VARCHAR(20)  PRIMARY KEY,
    product_name        TEXT         NOT NULL,
    category_id         INT          REFERENCES categories(category_id),
    actual_price        NUMERIC(10,2),
    discounted_price    NUMERIC(10,2),
    discount_percentage NUMERIC(5,2),
    rating              NUMERIC(3,1),
    rating_count        INT,
    about_product       TEXT,
    img_link            TEXT,
    product_link        TEXT
);

-- User reviews table
CREATE TABLE reviews (
    review_id       VARCHAR(50)  PRIMARY KEY,
    product_id      VARCHAR(20)  REFERENCES products(product_id),
    user_id         VARCHAR(100),
    user_name       VARCHAR(200),
    review_title    TEXT,
    review_content  TEXT
);


-- ============================================================
-- SECTION 2 : DATA CLEANING VIEW
-- ============================================================
-- Real-world Amazon data has ₹ symbols, commas, % signs.
-- This view simulates the cleaned version after ETL.

CREATE OR REPLACE VIEW vw_products_clean AS
SELECT
    p.product_id,
    p.product_name,
    c.main_category,
    c.sub_category,
    p.actual_price,
    p.discounted_price,
    p.discount_percentage,
    ROUND(p.actual_price - p.discounted_price, 2)           AS savings_amount,
    p.rating,
    p.rating_count,
    -- Segment by rating
    CASE
        WHEN p.rating >= 4.5 THEN 'Excellent'
        WHEN p.rating >= 4.0 THEN 'Good'
        WHEN p.rating >= 3.5 THEN 'Average'
        ELSE                      'Poor'
    END AS rating_segment,
    -- Segment by discount
    CASE
        WHEN p.discount_percentage >= 70 THEN 'Mega Deal'
        WHEN p.discount_percentage >= 50 THEN 'High Discount'
        WHEN p.discount_percentage >= 30 THEN 'Moderate Discount'
        ELSE                                   'Low Discount'
    END AS discount_segment
FROM products  p
JOIN categories c ON p.category_id = c.category_id;


-- ============================================================
-- SECTION 3 : BUSINESS KPI QUERIES
-- ============================================================

-- ─────────────────────────────────────────────────────────────
-- Q1. Category-level Revenue & Performance Overview
--     (Analyst classic: GROUP BY + multiple aggregates)
-- ─────────────────────────────────────────────────────────────
SELECT
    main_category,
    COUNT(DISTINCT product_id)                        AS total_products,
    ROUND(AVG(actual_price), 2)                       AS avg_actual_price,
    ROUND(AVG(discounted_price), 2)                   AS avg_selling_price,
    ROUND(AVG(discount_percentage), 2)                AS avg_discount_pct,
    ROUND(AVG(rating), 2)                             AS avg_rating,
    SUM(rating_count)                                 AS total_reviews,
    -- Revenue potential (selling price × review volume as demand proxy)
    ROUND(SUM(discounted_price * rating_count), 2)    AS estimated_revenue_proxy
FROM vw_products_clean
GROUP BY main_category
ORDER BY estimated_revenue_proxy DESC;


-- ─────────────────────────────────────────────────────────────
-- Q2. Top 10 Products by Review Volume (Demand Ranking)
--     (ORDER BY + LIMIT – most common interview question)
-- ─────────────────────────────────────────────────────────────
SELECT
    product_id,
    SUBSTRING(product_name, 1, 60)  AS product_short_name,
    main_category,
    discounted_price,
    rating,
    rating_count,
    savings_amount
FROM vw_products_clean
ORDER BY rating_count DESC
LIMIT 10;


-- ─────────────────────────────────────────────────────────────
-- Q3. Window Function – Product Rank Within Each Category
--     (RANK, DENSE_RANK, ROW_NUMBER – asked in 90% of interviews)
-- ─────────────────────────────────────────────────────────────
SELECT
    product_id,
    SUBSTRING(product_name, 1, 50)   AS product_name,
    main_category,
    rating,
    rating_count,
    discounted_price,
    RANK()       OVER (PARTITION BY main_category ORDER BY rating DESC, rating_count DESC)  AS rank_by_rating,
    DENSE_RANK() OVER (PARTITION BY main_category ORDER BY discounted_price ASC)            AS rank_cheapest,
    ROW_NUMBER() OVER (PARTITION BY main_category ORDER BY savings_amount DESC)             AS row_num_savings
FROM vw_products_clean;


-- ─────────────────────────────────────────────────────────────
-- Q4. Top 3 Products per Category (Typical Interview Problem)
--     (CTE + ROW_NUMBER filter)
-- ─────────────────────────────────────────────────────────────
WITH ranked_products AS (
    SELECT
        product_id,
        product_name,
        main_category,
        rating,
        rating_count,
        discounted_price,
        ROW_NUMBER() OVER (
            PARTITION BY main_category
            ORDER BY rating DESC, rating_count DESC
        ) AS rn
    FROM vw_products_clean
)
SELECT
    main_category,
    rn               AS rank_in_category,
    product_id,
    SUBSTRING(product_name, 1, 55) AS product_name,
    rating,
    rating_count,
    discounted_price
FROM ranked_products
WHERE rn <= 3
ORDER BY main_category, rn;


-- ─────────────────────────────────────────────────────────────
-- Q5. Discount Effectiveness Analysis
--     (Does higher discount → more reviews / higher rating?)
-- ─────────────────────────────────────────────────────────────
SELECT
    discount_segment,
    COUNT(*)                         AS product_count,
    ROUND(AVG(discount_percentage),1) AS avg_discount_pct,
    ROUND(AVG(rating), 2)            AS avg_rating,
    ROUND(AVG(rating_count), 0)      AS avg_review_count,
    ROUND(AVG(discounted_price), 2)  AS avg_selling_price
FROM vw_products_clean
GROUP BY discount_segment
ORDER BY avg_discount_pct DESC;


-- ─────────────────────────────────────────────────────────────
-- Q6. Price Bucket Analysis
--     (CASE bucketing – very common in data analyst rounds)
-- ─────────────────────────────────────────────────────────────
SELECT
    CASE
        WHEN discounted_price < 500    THEN 'Under ₹500'
        WHEN discounted_price < 1000   THEN '₹500 – ₹999'
        WHEN discounted_price < 5000   THEN '₹1000 – ₹4999'
        WHEN discounted_price < 10000  THEN '₹5000 – ₹9999'
        ELSE                                'Above ₹10000'
    END                                  AS price_bucket,
    COUNT(*)                             AS product_count,
    ROUND(AVG(rating), 2)                AS avg_rating,
    SUM(rating_count)                    AS total_reviews,
    ROUND(AVG(discount_percentage), 1)   AS avg_discount_pct
FROM vw_products_clean
GROUP BY price_bucket
ORDER BY MIN(discounted_price);


-- ─────────────────────────────────────────────────────────────
-- Q7. Running Total of Reviews by Category
--     (Cumulative SUM – window function must-know)
-- ─────────────────────────────────────────────────────────────
WITH category_reviews AS (
    SELECT
        main_category,
        sub_category,
        SUM(rating_count) AS total_reviews
    FROM vw_products_clean
    GROUP BY main_category, sub_category
)
SELECT
    main_category,
    sub_category,
    total_reviews,
    SUM(total_reviews) OVER (
        PARTITION BY main_category
        ORDER BY total_reviews DESC
    ) AS cumulative_reviews_in_category,
    ROUND(
        100.0 * total_reviews / SUM(total_reviews) OVER (PARTITION BY main_category),
        2
    ) AS pct_of_category_reviews
FROM category_reviews
ORDER BY main_category, total_reviews DESC;


-- ─────────────────────────────────────────────────────────────
-- Q8. Customer Sentiment Bucketing
--     (Rating distribution – used in product analytics)
-- ─────────────────────────────────────────────────────────────
SELECT
    rating_segment,
    COUNT(*)                          AS product_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_total,
    ROUND(AVG(discounted_price), 2)   AS avg_price,
    SUM(rating_count)                 AS total_reviews
FROM vw_products_clean
GROUP BY rating_segment
ORDER BY AVG(rating) DESC;


-- ─────────────────────────────────────────────────────────────
-- Q9. LAG / LEAD – Price Comparison Within Category
--     (Advanced window: asked in Amazon, Flipkart interviews)
-- ─────────────────────────────────────────────────────────────
SELECT
    product_id,
    SUBSTRING(product_name, 1, 45) AS product_name,
    main_category,
    discounted_price,
    LAG(discounted_price)  OVER (PARTITION BY main_category ORDER BY discounted_price) AS prev_product_price,
    LEAD(discounted_price) OVER (PARTITION BY main_category ORDER BY discounted_price) AS next_product_price,
    discounted_price
        - LAG(discounted_price) OVER (PARTITION BY main_category ORDER BY discounted_price) AS price_gap_from_prev
FROM vw_products_clean
ORDER BY main_category, discounted_price;


-- ─────────────────────────────────────────────────────────────
-- Q10. NTILE – Divide Products into Performance Quartiles
--      (Quartile analysis – used in business reporting)
-- ─────────────────────────────────────────────────────────────
SELECT
    product_id,
    SUBSTRING(product_name, 1, 50)   AS product_name,
    main_category,
    rating,
    rating_count,
    discounted_price,
    NTILE(4) OVER (ORDER BY rating DESC, rating_count DESC) AS performance_quartile
FROM vw_products_clean
ORDER BY performance_quartile, rating DESC;


-- ─────────────────────────────────────────────────────────────
-- Q11. Products with Above-Average Rating in Their Category
--      (Subquery / CTE comparison – classic SQL pattern)
-- ─────────────────────────────────────────────────────────────
WITH category_avg AS (
    SELECT
        main_category,
        ROUND(AVG(rating), 2) AS category_avg_rating
    FROM vw_products_clean
    GROUP BY main_category
)
SELECT
    p.product_id,
    SUBSTRING(p.product_name, 1, 55) AS product_name,
    p.main_category,
    p.rating,
    ca.category_avg_rating,
    ROUND(p.rating - ca.category_avg_rating, 2) AS above_avg_by
FROM vw_products_clean  p
JOIN category_avg       ca ON p.main_category = ca.main_category
WHERE p.rating > ca.category_avg_rating
ORDER BY above_avg_by DESC;


-- ─────────────────────────────────────────────────────────────
-- Q12. Most Reviewed Users (Power Reviewers)
--      (JOIN reviews → products → insight)
-- ─────────────────────────────────────────────────────────────
SELECT
    r.user_id,
    r.user_name,
    COUNT(r.review_id)                    AS total_reviews_given,
    COUNT(DISTINCT r.product_id)          AS unique_products_reviewed,
    ROUND(AVG(p.rating), 2)               AS avg_rating_of_reviewed,
    ROUND(AVG(p.discounted_price), 2)     AS avg_price_of_reviewed
FROM reviews  r
JOIN products p ON r.product_id = p.product_id
GROUP BY r.user_id, r.user_name
HAVING COUNT(r.review_id) >= 3
ORDER BY total_reviews_given DESC
LIMIT 20;


-- ─────────────────────────────────────────────────────────────
-- Q13. Category Contribution to Total Revenue (%)
--      (Percent of total – must-know for business dashboards)
-- ─────────────────────────────────────────────────────────────
WITH revenue_by_cat AS (
    SELECT
        main_category,
        SUM(discounted_price * rating_count) AS cat_revenue
    FROM vw_products_clean
    GROUP BY main_category
)
SELECT
    main_category,
    ROUND(cat_revenue, 2)                                          AS estimated_revenue,
    ROUND(
        100.0 * cat_revenue / SUM(cat_revenue) OVER (),
        2
    )                                                              AS revenue_share_pct,
    SUM(ROUND(100.0 * cat_revenue / SUM(cat_revenue) OVER (), 2))
        OVER (ORDER BY cat_revenue DESC)                           AS cumulative_pct
FROM revenue_by_cat
ORDER BY cat_revenue DESC;


-- ─────────────────────────────────────────────────────────────
-- Q14. Best Value Products (High Rating + High Discount + Low Price)
--      (Multi-KPI scoring – business intelligence style)
-- ─────────────────────────────────────────────────────────────
WITH value_score AS (
    SELECT
        product_id,
        product_name,
        main_category,
        discounted_price,
        rating,
        discount_percentage,
        rating_count,
        -- Weighted composite value score
        ROUND(
            (rating * 20)
            + (discount_percentage * 0.3)
            - (discounted_price * 0.001)
            + (LEAST(rating_count, 50000) / 1000.0)
        , 2) AS value_score
    FROM vw_products_clean
)
SELECT
    RANK() OVER (ORDER BY value_score DESC) AS value_rank,
    product_id,
    SUBSTRING(product_name, 1, 55) AS product_name,
    main_category,
    discounted_price,
    rating,
    discount_percentage,
    rating_count,
    value_score
FROM value_score
ORDER BY value_score DESC
LIMIT 20;


-- ─────────────────────────────────────────────────────────────
-- Q15. Anomaly Detection – Suspiciously High Discounts
--      (Data Quality / Fraud-detection style query)
-- ─────────────────────────────────────────────────────────────
WITH stats AS (
    SELECT
        main_category,
        AVG(discount_percentage)                                AS avg_disc,
        STDDEV(discount_percentage)                             AS std_disc
    FROM vw_products_clean
    GROUP BY main_category
)
SELECT
    v.product_id,
    SUBSTRING(v.product_name, 1, 55) AS product_name,
    v.main_category,
    v.discount_percentage,
    ROUND(s.avg_disc, 2)             AS category_avg_discount,
    ROUND(s.std_disc, 2)             AS category_stddev,
    ROUND(
        (v.discount_percentage - s.avg_disc) / NULLIF(s.std_disc, 0),
        2
    )                                AS z_score
FROM vw_products_clean v
JOIN stats s ON v.main_category = s.main_category
WHERE ABS((v.discount_percentage - s.avg_disc) / NULLIF(s.std_disc, 0)) > 2
ORDER BY z_score DESC;


-- ============================================================
-- SECTION 4 : STORED PROCEDURE (Advanced – for Portfolio)
-- ============================================================

-- Procedure: Get product summary report for any category
CREATE OR REPLACE PROCEDURE sp_category_report(IN p_category VARCHAR)
LANGUAGE plpgsql AS $$
DECLARE
    v_count INT;
    v_avg_rating NUMERIC;
    v_top_product TEXT;
BEGIN
    SELECT COUNT(*), ROUND(AVG(rating),2)
    INTO v_count, v_avg_rating
    FROM vw_products_clean
    WHERE main_category ILIKE p_category;

    SELECT product_name INTO v_top_product
    FROM vw_products_clean
    WHERE main_category ILIKE p_category
    ORDER BY rating DESC, rating_count DESC
    LIMIT 1;

    RAISE NOTICE '===== Category Report: % =====', p_category;
    RAISE NOTICE 'Total Products : %', v_count;
    RAISE NOTICE 'Avg Rating     : %', v_avg_rating;
    RAISE NOTICE 'Top Product    : %', v_top_product;
END;
$$;

-- Usage: CALL sp_category_report('Electronics');


-- ============================================================
-- SECTION 5 : INDEXES (Performance Optimisation – shows depth)
-- ============================================================

CREATE INDEX IF NOT EXISTS idx_products_category   ON products(category_id);
CREATE INDEX IF NOT EXISTS idx_products_rating      ON products(rating DESC);
CREATE INDEX IF NOT EXISTS idx_products_price       ON products(discounted_price);
CREATE INDEX IF NOT EXISTS idx_reviews_product      ON reviews(product_id);
CREATE INDEX IF NOT EXISTS idx_reviews_user         ON reviews(user_id);


-- ============================================================
-- END OF PROJECT
-- ============================================================
-- Summary of techniques used:
--  ✅ DDL – CREATE TABLE, PRIMARY KEY, FOREIGN KEY
--  ✅ Views for reusable cleaned data
--  ✅ GROUP BY + multiple aggregates
--  ✅ CASE WHEN bucketing
--  ✅ CTEs (WITH clause) – simple & chained
--  ✅ Window Functions: RANK, DENSE_RANK, ROW_NUMBER, NTILE
--  ✅ LAG / LEAD for sequential comparisons
--  ✅ Running totals & cumulative percentages
--  ✅ Percent-of-total with SUM() OVER ()
--  ✅ Z-score anomaly detection (STDDEV)
--  ✅ Composite scoring (value score)
--  ✅ Stored Procedure (PL/pgSQL)
--  ✅ Indexes for query optimisation
-- ============================================================
