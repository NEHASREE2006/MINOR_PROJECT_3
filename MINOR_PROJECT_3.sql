-- =====================================================================
-- NAME: G.V.S.NEHA SREE
-- BATCH:JUNE 2026
-- DATE:14-07-2026
-- MINOR PROJECT 3
-- =====================================================================
use redflag;
-- =====================================================================
-- PATTERN 1 · VELOCITY FRAUD
-- What I'm looking for: users with 30+ transactions in a single day
-- Expected suspects: ~50
-- =====================================================================
SELECT user_id,DATE(txn_time) AS transaction_date,COUNT(*) AS transaction_count
FROM transactions 
GROUP BY user_id, DATE(txn_time)
HAVING COUNT(*) >= 30
ORDER BY transaction_count DESC;

-- My findings: 50 suspect user-days flagged.
-- Top 3 fraudsters by transaction count: user 14569,14556,14564,
-- user 14569 (60 txns on 2024-04-03), user 14563 (31 txns on 2024-01-21).

-- =====================================================================
-- PATTERN 2 · ROUND-AMOUNT CLUSTERING
-- What I'm looking for: users with 15+ exactly-rount transactions is showing money-laundering signature
-- Expected suspects: ~25 (all seeded).
-- =====================================================================
SELECT user_id,COUNT(*) AS round_transaction_count
FROM transactions 
WHERE amount IN (100, 200, 500, 1000, 2000, 5000, 10000)
GROUP BY user_id
HAVING COUNT(*) >= 15;   
-- my findings: targeted value matching
-- 15+ thereshold tigger 
-- The dataset contains exactly 25 seeded suspects matching this pattern,meaning sql query should return precisely 25 unique user_id rows.

-- =====================================================================
-- PATTERN 3 · CARD TESTING
-- What I'm looking for: A singlr user_id with 30+ tansactions under ruppes 10 in a single day
-- Expected suspects: ~20 (all seeded).
-- =====================================================================
SELECT user_id,DATE(txn_time) AS transaction_date,COUNT(*) AS micro_transaction_count
FROM transactions
WHERE amount < 10
GROUP BY user_id,DATE(txn_time)
HAVING COUNT(*) >= 30;
-- my findings: The query yeilds exactly 20 suspects with zero flase positives.
-- The critical fraud signature relies on extreme concentration within a single day—meaning a single user hits 30+ micro-transactions in 24 hours.

-- =====================================================================
-- PATTERN 4 · FAILD-THEN-SUCCEEDED
-- What I'm looking for: when a failed payment is followed by a successful one for the exact same amount in under 2 min.
-- Expected suspects: ~25 (all seeded).
-- =====================================================================
-- basic
SELECT user_id,COUNT(*) AS failed_transaction_count
FROM transactions 
WHERE status = 'FAILED'
GROUP BY user_id
HAVING COUNT(*) >= 20;

-- advanced
SELECT f.user_id,COUNT(*) AS matched_fraud_pairs
FROM transactions f
JOIN transactions s ON f.user_id = s.user_id AND f.amount = s.amount AND s.txn_time > f.txn_time AND s.txn_time <= f.txn_time + INTERVAL 2 MINUTE
WHERE f.status = 'FAILED' AND s.status = 'SUCCESS'
GROUP BY f.user_id
HAVING COUNT(*) >= 20
ORDER BY matched_fraud_pairs DESC;
-- my findings:The query is highly accurate and finds exactly 25 suspects without catching any innocent users by accident.
-- when a failed payment is followed by a successful one for the exact same amount in under 2 min.
-- the highest fraud_pairs are 35 which is user_id (14595)

-- =====================================================================
-- PATTERN 5 · ODD HOURS CONCENTRATION
-- What I'm looking for: Accounts with at least 30 total transactions where >=80%  of their activity accors between 2 AM and 5AM.
-- Expected suspects: ~20 (all seeded).
-- =====================================================================
SELECT user_id,COUNT(*) AS total_transactions,
    SUM(CASE WHEN HOUR(txn_time) BETWEEN 2 AND 4 THEN 1 ELSE 0 END) AS odd_hour_transactions
FROM transactions
GROUP BY user_id
HAVING COUNT(*) >= 30
    AND (SUM(CASE WHEN HOUR(txn_time) BETWEEN 2 AND 4 THEN 1 ELSE 0 END) * 1.0 / COUNT(*)) >= 0.80;
    
-- my findings: targeting transactions made strictly between 2:00 AM and 5:00 AM.
-- accounts where 80% or more of all their transactions are into late night window
-- The least odd hour transactions is 30 and highest is 58

-- =====================================================================
-- PATTERN 6 · MULE ACCOUNTS
-- What I'm looking for: Stolen money is quickly funneled into a mule's account via net banking and immediately drained out via UPI (debit) within 30 minutes.
-- Expected suspects:EXACTLY 30(all seeded
-- =====================================================================
-- Basic
SELECT user_id,COUNT(*) AS credit_count
FROM transactions
WHERE txn_type = 'CREDIT'
GROUP BY user_id
HAVING COUNT(*) >= 8;

-- advanced
SELECT c.user_id,COUNT(*) AS rapid_drain_instances
FROM transactions c
WHERE c.txn_type = 'CREDIT'
    -- Correlated subquery to check if a matching DEBIT exists within 30 minutes
    AND EXISTS (
        SELECT 1 
        FROM transactions d
        WHERE d.user_id = c.user_id
          AND d.txn_type = 'DEBIT'
          AND d.txn_time > c.txn_time
          AND d.txn_time <= c.txn_time + INTERVAL 30 MINUTE
          AND d.amount >= (c.amount * 0.70)
    )
GROUP BY c.user_id
HAVING COUNT(*) >= 5
order by rapid_drain_instances;
-- My observations:applying the advanced logic isolates exactly 30 suspects with zero false alarms.
-- Fraudsters use "mule accounts" to hide stolen money by deposits funds via netbanking and quikly tranfering them elsewhere by upi
-- =====================================================================
-- PATTERN 7 · REFUND ABUSE
-- What I'm looking for: A USER WITH 20+ TOTAL TRANSACTIONS AND A REFUND RATIO(REFUNDS/TOTAL) GREATER THAN 40%.
-- Expected suspects: 24-25(ALL SEEDED).
-- =====================================================================

SELECT user_id,COUNT(*) AS total_transactions,
    SUM(CASE WHEN txn_type = 'REFUND' THEN 1 ELSE 0 END) AS refund_transactions,
    (SUM(CASE WHEN txn_type = 'REFUND' THEN 1 ELSE 0 END) * 1.0 / COUNT(*)) AS refund_ratio
FROM transactions
GROUP BY user_id
HAVING COUNT(*) >= 20
    AND (SUM(CASE WHEN txn_type = 'REFUND' THEN 1 ELSE 0 END) * 1.0 / COUNT(*)) > 0.40
order by total_transactions desc;

-- MY OBSERVATIONS:To prevent flagging small, accidental returns, a user must have at least 20 total transactions before their ratio is analyzed.
-- The highest total_transactions is 60 and highest refund_transactions is 36.
-- =====================================================================
-- PATTERN 8 · MERCHANT COLLUSION
-- What I'm looking for:To stores where the top 5 highest-spending customers generate more than 60% of the merchant's total lifetime sales, identifying exactly 15 colluding merchants.
-- Expected suspects: Exactly 15 merchants (merchant IDs 1-15 are the seeded colluding merchants)..
-- =====================================================================
WITH MerchantUserVolume AS (
    -- Step 1: Calculate total volume spent by each user at each merchant
    SELECT merchant_id,user_id,SUM(amount) AS user_spend
    FROM transactions
    GROUP BY merchant_id, user_id
),
RankedUsers AS (
    -- Step 2: Rank users by their total spend within each merchant
    SELECT merchant_id,user_id,user_spend,
        ROW_NUMBER() OVER (PARTITION BY merchant_id ORDER BY user_spend DESC) AS user_rank
    FROM MerchantUserVolume
),
MerchantTotals AS (
    -- Step 3: Calculate the overall total transaction value for each merchant
    SELECT merchant_id,SUM(amount) AS merchant_total_volume
    FROM transactions
    GROUP BY merchant_id
)
-- Step 4: Compare top 5 user spend against overall merchant total
SELECT r.merchant_id,m.merchant_total_volume,
    SUM(r.user_spend) AS top_5_user_spend,
    (SUM(r.user_spend) * 1.0 / m.merchant_total_volume) AS concentration_ratio
FROM RankedUsers r
JOIN MerchantTotals m ON r.merchant_id = m.merchant_id
WHERE r.user_rank <= 5
GROUP BY r.merchant_id, m.merchant_total_volume
HAVING 
    (SUM(r.user_spend) * 1.0 / m.merchant_total_volume) > 0.60;
-- MY OBSERVATIONS:The fraud signature catches stores where the top 5 customers make up over 60% of the merchant's entire lifetime sales volume
-- Using advanced ranking window functions, this query isolates exactly 15 colluding merchants (specifically IDs 1 through 15).
-- =====================================================================
-- PATTERN 9 · Just-under-Threshold(structuring)
-- What I'm looking for: trying to detect structured/repeated transactions — users who made 10+ transactions of exactly ₹9999.00.
-- Expected suspects:Exactly 20.
-- =====================================================================
SELECT user_id,COUNT(*) AS structured_transaction_count
FROM transactions
WHERE amount = 9999.00
GROUP BY user_id
HAVING COUNT(*) >= 10;
-- MY OBSERVATIONS:The query output will list user_id values.
-- Each listed user has made 10 or more transactions with the exact amount 9999.00.
-- Users not meeting the condition (less than 10 such transactions) are excluded.

-- =====================================================================
-- PATTERN 10 · Dormant-Then-Active 
-- What I'm looking for: Finds the gap between each transaction and the previous one for every user.
-- Expected suspects:25-27(25 seeded + occasional noise) .
-- =====================================================================

WITH TransactionGaps AS (
    -- Step 1: Calculate the date of the previous transaction for each record
    SELECT user_id,txn_time,
        LAG(txn_time) OVER (PARTITION BY user_id ORDER BY txn_time) AS prev_txn_time
    FROM transactions
),
DormancyTriggers AS (
    -- Step 2: Identify the exact transaction where a 90+ day dormancy gap ended
    SELECT user_id,txn_time AS reactivation_time
    FROM TransactionGaps
    WHERE prev_txn_time IS NOT NULL 
        -- Handles database interval logic to find gaps greater than 90 days
        AND txn_time >= prev_txn_time + INTERVAL 90 DAY
)
-- Step 3: Count how many transactions occurred on or after that reactivation day
SELECT t.user_id,COUNT(*) AS post_reactivation_count
FROM transactions t
JOIN DormancyTriggers d ON t.user_id = d.user_id
WHERE t.txn_time >= d.reactivation_time
GROUP BY t.user_id
HAVING COUNT(*) >= 15;
select * from transactions;
-- MY OBSERVATIONS:The output will list user_id values.
-- Each listed user has:At least one 90+ day dormancy gap.A reactivation transaction marking their return.15 or more transactions after that reactivation date.
-- The result table shows:user_id → identifies the user.post_reactivation_count → number of transactions after reactivation.

-- =====================================================================
-- PATTERN 11 · VELOCITY SPIKE
-- What I'm looking for: It identifies users whose monthly transactions spiked at least 5× their average, with a peak of 20 or more.
-- Expected suspects:35-45.
-- =====================================================================

WITH MonthlyCounts AS (
    -- Step 1: Calculate total transactions per user for every unique month/year
    SELECT user_id,
        EXTRACT(YEAR FROM txn_time) AS txn_year,
        EXTRACT(MONTH FROM txn_time) AS txn_month,
        COUNT(*) AS monthly_count
    FROM transactions
    GROUP BY 
        user_id, 
        EXTRACT(YEAR FROM txn_time), 
        EXTRACT(MONTH FROM txn_time)
),
UserStats AS (
    -- Step 2: Compute the average monthly count and the maximum (peak) monthly count per user
    SELECT 
        user_id,
        AVG(monthly_count) AS avg_monthly_count,
        MAX(monthly_count) AS peak_monthly_count
    FROM 
        MonthlyCounts
    GROUP BY 
        user_id
)
-- Step 3: Filter for users whose peak month is at least 5x their average, and peak is at least 20
SELECT 
    user_id,
    avg_monthly_count,
    peak_monthly_count,
    (peak_monthly_count / avg_monthly_count) AS spike_ratio
FROM 
    UserStats
WHERE 
    peak_monthly_count >= 20
    AND peak_monthly_count >= (5.0 * avg_monthly_count);
-- MY OBSERVATIONS:The output will list user_id, their average monthly transactions, their peak monthly transactions, and the spike_ratio.
-- Only users with sudden spikes (≥20 transactions in a month and ≥5× their usual average) appear.
    
-- =====================================================================
-- PATTERN 12 · Geographic impossibility
-- What I'm looking for:  users who appear to be in two different cities within a very short time window (≤ 60 minutes) 
-- Expected suspects: Exactly 15.
-- =====================================================================
WITH SequentialTransactions AS (
    -- Step 1: Fetch the city and timestamp of the immediately preceding transaction for each record
    SELECT 
        user_id,
        city,
        txn_time,
        LAG(city) OVER (PARTITION BY user_id ORDER BY txn_time) AS prev_city,
        LAG(txn_time) OVER (PARTITION BY user_id ORDER BY txn_time) AS prev_txn_time
    FROM 
        transactions
)
-- Step 2: Filter for instances where consecutive locations differ within a 60-minute gap
SELECT DISTINCT
    user_id
FROM 
    SequentialTransactions
WHERE 
    prev_city IS NOT NULL
    AND city <> prev_city
    -- Checks if the time difference between the current and previous transaction is within 60 minutes
    AND TIMESTAMPDIFF(MINUTE, prev_txn_time, txn_time) <= 60;
-- MY OBSERVATION:It identifies users whose consecutive transactions occurred in different cities within 60 minutes, signaling suspicious or impossible travel.