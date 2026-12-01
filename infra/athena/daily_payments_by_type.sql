-- Daily volume by payment type, straight from the bronze Parquet files.
-- The dt filter reads only the partitions of those days (partition projection).
select
    dt,
    payment_type,
    count(*) as transaction_count,
    round(sum(amount), 2) as total_amount
from transactions
where dt between '2026-11-25' and '2026-11-27'
group by dt, payment_type
order by dt, payment_type;
