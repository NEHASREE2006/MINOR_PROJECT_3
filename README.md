# RedFlag - Fraud Detection with SQL

This project is about finding fraud in payment data using only SQL.  
It is based on The Unlox Academy minor project brief.

## Dataset
- One table: `transactions`
- 200,000 rows (Jan–Jun 2024)
- Columns: txn_id, user_id, merchant_id, amount, txn_time, status, payment_mode, city, txn_type

## Fraud Patterns
1. Velocity Fraud – 30+ txns/day
2. Round Amounts – 15+ clean round numbers
3. Card Testing – 30+ txns < ₹10/day
4. Failed Then Succeeded – 20+ failed retries
5. Odd Hour – 80%+ txns between 2–5 AM
6. Mule Accounts – credits then debits
7. Refund Abuse – refund ratio > 40%
8. Merchant Collusion – top 5 users > 60% volume
9. Just Under Threshold – 10+ txns at ₹9,999
10. Dormant Then Active – 90+ day gap then burst
11. Velocity Spike – peak month ≥ 5× average
12. Geographic Impossibility – two cities within 60 mins

## Deliverable
- `RedFlag.sql` → contains all 12 queries with comments and findings.
