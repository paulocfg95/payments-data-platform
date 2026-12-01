-- Data quality in bronze, before the silver layer cleans it:
-- duplicated transaction ids and null values, per day.
select
    dt,
    count(*) as row_count,
    count(*) - count(distinct transaction_id) as duplicated_rows,
    count_if(customer_cpf is null) as null_customer_cpf,
    count_if(amount is null) as null_amount
from transactions
where dt between '2026-11-25' and '2026-11-27'
group by dt
order by dt;
