                                      Deeper Business Questions 🕵️
											
•   'Seasonal Sales Analysis: Identify the months or seasons with the highest order volume and revenue.' 
    'Also, determine if there's a specific product category that performs significantly better during these periods.'
	'Use the order_purchase_timestamp column for this analysis.''
	
   
   with monthlysales as (
    -- 1. aggregate total revenue and total orders for every month
    select
        to_char(O.order_purchase_timestamp, 'YYYY') as sale_year,
        to_char(O.order_purchase_timestamp, 'Month') as sale_month,
        sum(OI.price) as monthly_revenue,
        count(distinct O.order_id) as monthly_orders
    from orders as O
    inner join order_items as OI on O.order_id = OI.order_id
    group by 1, 2
),
categoryperformance as (
    -- 2. calculate category revenue per month and rank categories within that month
    select
        to_char(O.order_purchase_timestamp, 'YYYY') as sale_year,
        to_char(O.order_purchase_timestamp, 'Month') as sale_month,
        P.product_category,
        sum(OI.price) as category_revenue,
        -- rank categories within each month based on revenue (highest revenue gets rank 1)
        row_number() over(
            partition by to_char(O.order_purchase_timestamp, 'YYYY'), to_char(O.order_purchase_timestamp, 'Month')
            order by sum(OI.price) desc
        ) as category_rank
    from orders as O
    inner join order_items as OI on O.order_id = OI.order_id
    inner join products as P on OI.product_id = P.product_id
    group by 1, 2, 3
)
-- 3. combine the monthly totals with the top-performing category for that month
    select MS.sale_year,MS.sale_month,MS.monthly_revenue,MS.monthly_orders,
    CP.product_category as top_category_for_month
    from monthlysales as MS
    inner join categoryperformance as CP
    on MS.sale_year = CP.sale_year and MS.sale_month = CP.sale_month
    where CP.category_rank = 1 -- filters the results to show only the top category for each month
    order by MS.monthly_revenue desc, MS.monthly_orders desc;
	
•	'Seller-Customer Proximity: Analyze if there's a correlation between the geographical distance''
    'between the seller and the customer and the freight_value.''
	'You'd need to use the geolocation table to find latitudes and longitudes for both the seller and '
	'customer zip codes. This is a very advanced query that may require calculating a distance formula' 
	'(e.g., Haversine formula) in your SQL query, which some database systems support.'


with orderproximity as (
    -- cte: join all necessary tables to map customer state to seller state for each item
    select OI.freight_value,C.customer_state,S.seller_state,
        -- create a flag for proximity
        case
            when C.customer_state = S.seller_state then 'Same State'
            else 'Different State'
        end as proximity_group
    from order_items as OI
    inner join orders as O on OI.order_id = O.order_id
    inner join customers as C on O.customer_id = C.customer_id
    inner join sellers as S on OI.seller_id = S.seller_id
)
-- final select: aggregate the average freight value and order count by proximity
   select proximity_group,count(freight_value) as total_items,
    round(avg(freight_value)::numeric, 2) as average_freight_value
   from orderproximity
   group by proximity_group
   order by average_freight_value desc;
	
	
•	'Customer Loyalty and Churn: What is the average time between a customer's first and second order? '
    ''(This requires self-joining the orders table or using window functions).'

	with customerordersranked as (
    -- 1. map order to unique customer and rank all their orders chronologically
    select C.customer_unique_id,O.order_purchase_timestamp,
        -- use a window function to assign a sequence number to each order per unique customer
        row_number() over (
            partition by C.customer_unique_id
            order by O.order_purchase_timestamp asc
        ) as order_sequence
    from orders as O
    inner join customers as C on O.customer_id = C.customer_id
),
firstandsecondorders as (
    -- 2. select only the first and second orders for customers who have made at least two orders
    select
        customer_unique_id,
        -- use max/case to pivot the data, getting the first and second times on one row
        max(case when order_sequence = 1 then order_purchase_timestamp end) as first_order_time,
        max(case when order_sequence = 2 then order_purchase_timestamp end) as second_order_time
    from customerordersranked
    where order_sequence <= 2
    group by customer_unique_id
)
-- 3. calculate the average difference (in days) between the first and second orders
    select
    -- calculate difference in seconds (epoch), then divide by seconds in a day (86400)
   avg(extract(epoch from (second_order_time - first_order_time))) / (60 * 60 * 24) as Avg_Days_Between_Orders
   from firstandsecondorders
   where second_order_time is not null; -- filters to include only customers who made a second order
	
	
•	'High-Value Customers: Who are the top 5% of customers in terms of total spending,''
    ''and what are the most common product categories they purchase?'
	'This requires ranking customers by their total spend.'

	with customerspending as (
    -- 1. calculate total spending per unique customer and rank them by percentile
    select
        C.customer_unique_id,
        sum(OI.price) as total_spending,
        -- percent_rank() gives a value from 0 (lowest spender) to 1 (highest spender).
        percent_rank() over (order by sum(OI.price) desc) as spending_percent_rank
    from orders as O
    inner join customers as C on O.customer_id = C.customer_id
    inner join order_items as OI on O.order_id = OI.order_id
    group by 1
),
top5percentcustomers as (
    -- 2. select the unique ids of the top 5% spenders
    select customer_unique_id
    from customerspending
    where spending_percent_rank <= 0.05
)
-- 3. find the most purchased product categories by this top 5% group
    select
      P.product_category,
      count(O.order_id) as orders_count
   from orders as O
   inner join customers as C on O.customer_id = C.customer_id
-- join only the orders belonging to the high-value customers
   inner join top5percentcustomers as TPC on C.customer_unique_id = TPC.customer_unique_id
   inner join order_items as OI on O.order_id = OI.order_id
   inner join products as P on OI.product_id = P.product_id
   group by 1
   order by orders_count desc;
	
	
•	'Review Score Decay: Does the average review_score change over time? '
    'For example, are recent orders receiving higher or lower scores than older orders?'

    select
    to_char(R.review_creation_date, 'YYYY') as review_year,
    to_char(R.review_creation_date, 'Month') as review_month,
    count(R.review_id) as total_reviews,
    avg(R.review_score) as average_score
    from order_reviews as R
    group by 1, 2
    order by review_year asc, review_month asc;
	
•	'Seller-Customer Relationship: What is the distribution of review_score for orders where the seller and '
    'customer are from the same state versus different states?'
	
    with ordergeography as (
    -- 1. map orders to customer and seller states and assign a proximity group
    select
        R.review_score,
        case
            when C.customer_state = S.seller_state then 'Same State'
            else 'Different State'
        end as geography_type
    from orders as O
    inner join customers as C on O.customer_id = C.customer_id
    inner join order_items as OI on O.order_id = OI.order_id
    inner join sellers as S on OI.seller_id = S.seller_id
    inner join order_reviews as R on O.order_id = R.order_id
)
-- 2. aggregate the results to find the average score and count for each group
   select
    geography_type,
    count(review_score) as total_reviews,
    round(avg(review_score)::numeric, 4) as average_review_score,
    -- calculate the percentage distribution of each score within the proximity group
    sum(case when review_score = 5 then 1 else 0 end) * 100.0 / count(review_score) as percent_score_5,
    sum(case when review_score = 1 then 1 else 0 end) * 100.0 / count(review_score) as percent_score_1
    from ordergeography
    group by geography_type;
	
________________________________________
                              Advanced Analytics & Optimization Questions 🚀
							  
•	'Payment Method Analysis: Do certain payment_type methods correlate with a higher number of payment_installments? 
     For example, do 'credit_card' payments have more installments on average than other types?'

	 select payment_type,avg(payment_installments) as avg_payment_installment from payments
	 group by payment_type
	 order by avg_payment_installment desc ;
	 
•	'Product Performance vs. Description: Is there a relationship between product_description_length and product_score?' 
    ' Does a more detailed description lead to a higher review score?'
	
	with productmetrics as (
    -- cte 1: calculate the average review score for each unique product
    select
        P.product_id,
        P.product_description_length,
        avg(R.review_score) as average_review_score
    from products as P
    inner join order_items as OI on P.product_id = OI.product_id
    inner join order_reviews as R on OI.order_id = R.order_id
    group by P.product_id, P.product_description_length
)
-- final select: group results into length buckets to analyze the trend
select
    -- create buckets (e.g., 500 characters wide)
    (floor(PM.product_description_length / 500) * 500) as description_length_bucket_start,
   count(PM.product_id) as total_products_in_bucket,
    round(avg(PM.average_review_score)::numeric, 4) as avg_score_in_bucket
   from productmetrics as PM
   where PM.product_description_length is not null
   group by 1
   order by 1 asc;
   
•	'Shipping Cost Efficiency: How does the average freight_value per item vary by state?' 
     'Are there certain states where shipping is disproportionately expensive?'
	 
    select C.customer_state,count(OI.order_item_id) as total_items_shipped,
    round(avg(OI.freight_value)::numeric, 2) as average_freight_value_per_item
   from order_items as OI
   inner join orders as O on OI.order_id = O.order_id
   inner join customers as C on O.customer_id = C.customer_id
   group by C.customer_state
   having count(OI.order_item_id) > 100 -- Filters out states with low order volume for reliable averages
   order by average_freight_value_per_item desc;
	 
	 
•	'Seller Geographic Concentration: What is the average number of unique sellers per seller_city? '
    'This helps in understanding seller density and market competition.'

	with citysellercounts as (
    -- 1. Count the number of unique sellers in each city
    select seller_city,count(distinct seller_id) as seller_count from sellers
    group by 1
)
-- 2. Calculate the average of those counts across all cities
   select round(avg(seller_count)::numeric, 2) as average_unique_sellers_per_city
   from citysellercounts;

________________________________________
                      Hypothetical Scenario Questions (Great for Storytelling) 💡

•	'What If" Scenario: "If we wanted to improve our average review_score for orders,' 
     'which 10 sellers should we focus on based on their current average review_score?'

	select OI.seller_id,count(R.review_id) as total_reviews,
   round(avg(R.review_score)::numeric, 4) as average_review_score
   from order_items as OI
   inner join order_reviews as R on OI.order_id = R.order_id
   group by 1
   having count(R.review_id) >= 50 -- Filter: Focus only on sellers with at least 50 reviews
   order by average_review_score asc, total_reviews desc
   limit 10;
   
•	'Logistics Improvement: "We want to reduce late deliveries. Which states have the highest percentage of' 
    'late deliveries, and what is the average lateness in days for those states?'

	 with statelateness as (
    -- 1. determine if each order was late and calculate lateness in days
    select C.customer_state,O.order_id,
        -- check if delivered date is after estimated date
        case
            when O.order_delivered_customer_date > O.order_estimated_delivery_date then 1
            else 0
        end as is_late,
        -- calculate lateness in days (only positive difference matters)
        extract(epoch from (O.order_delivered_customer_date - O.order_estimated_delivery_date)) / (60 * 60 * 24) as lateness_days
    from orders as O
    inner join customers as C on O.customer_id = C.customer_id
    -- only consider orders that were actually delivered to calculate lateness accurately
    where O.order_delivered_customer_date is not null)
	
-- 2. aggregate metrics by state
   select customer_state,count(order_id) as total_delivered_orders,
    -- calculate percentage of late orders
    round((sum(is_late) * 100.0) / count(order_id)::numeric, 2) as late_delivery_percentage,
    -- calculate average lateness (only counting the late orders)
    round(avg(case when lateness_days > 0 then lateness_days end)::numeric, 2) as avg_lateness_days_for_late_orders
   from statelateness
   group by 1
   having count(order_id) >= 100 -- ensure a minimum volume of orders for reliable percentages
   order by late_delivery_percentage desc, avg_lateness_days_for_late_orders desc;
	
	
•	'Marketing Strategy: "We are planning a marketing campaign in a specific city.' 
    'Which cities have a high number of customers but a low average review_score,' 
    'suggesting an opportunity for improvement and targeted campaigns?'

	with cityreviewsummary as (
    -- 1. Aggregate review scores and customer counts by city
    select C.customer_city,count(distinct C.customer_id) as total_customers,
        round(avg(R.review_score)::numeric, 4) as average_review_score,
        count(R.review_id) as total_reviews
    from customers as C
    inner join orders as O on C.customer_id = O.customer_id
    inner join order_reviews as R on O.order_id = R.order_id
    group by 1
)
-- 2. Select cities with high volume and low score
   select customer_city,total_customers,total_reviews,average_review_score from cityreviewsummary
   where total_customers >= 100 -- Filter 1: High customer volume (e.g., at least 100 unique customers)
   and average_review_score <= 3.8 -- Filter 2: Low average satisfaction (Adjust '3.8' based on your overall average)
   order by total_customers desc, average_review_score asc;
	
By answering these questions, you'll be able to tell a compelling story about the data. Your portfolio project will not only showcase your SQL skills but also your ability to think critically and provide actionable business insights.


1. Predictive and Advanced Analytics 🔮

•''Customer Segmentation: Use the data to segment customers into groups'.
'You could use an RFM (Recency, Frequency, Monetary) analysis in SQL' '
'to classify customers as "High-Value," "At-Risk," or "New." 
'This shows you can identify different customer behaviors.'

  with rfm_base as (
    -- 1. Calculate R, F, and M metrics for each unique customer
    select C.customer_unique_id,
        -- Recency (R): Days since last purchase
        extract(day from (max(O.order_purchase_timestamp) - min(O.order_purchase_timestamp))) as total_days_active,
        extract(day from (current_timestamp - max(O.order_purchase_timestamp))) as recency_days,
        -- Frequency (F): Total number of unique orders
        count(distinct O.order_id) as frequency,
        -- Monetary (M): Total spending
        sum(OI.price) as monetary
    from customers as C
    inner join orders as O on C.customer_id = O.customer_id
    inner join order_items as OI on O.order_id = OI.order_id
    group by 1
),
rfm_ranked as (
    -- 2. Assign percentile ranks (NTILE) for scoring (1 is worst/low, 5 is best/high)
    select
        *,
        -- R-Score: 5 is most recent (lowest days)
        ntile(5) over (order by recency_days desc) as r_score,
        -- F-Score: 5 is highest frequency
        ntile(5) over (order by frequency asc) as f_score,
        -- M-Score: 5 is highest monetary value
        ntile(5) over (order by monetary asc) as m_score
    from rfm_base
)
-- 3. Combine scores and assign final segment classification
   select customer_unique_id,recency_days,frequency,monetary,(r_score + f_score + m_score) as rfm_total_score,
    case
        -- Best Customers: High R, High F, High M (Scores 4/5)
        when r_score >= 4 and f_score >= 4 and m_score >= 4 then 'High-Value/Champion'
        -- At-Risk: Low R, High F, High M (Bought a lot, but a long time ago)
        when r_score <= 2 and f_score >= 4 and m_score >= 4 then 'At-Risk/Loyal Lapsed'
        -- New Customers: High R, Low F, Low M
        when r_score >= 4 and f_score <= 2 and m_score <= 2 then 'New/Potential'
        -- Lost: Low R, Low F, Low M
        when r_score <= 2 and f_score <= 2 and m_score <= 2 then 'Lost/Churned'
        -- Potential: Mid R, Mid/High F, Mid M
        when r_score >= 3 and f_score >= 3 and m_score >= 3 then 'Potential/Engaged'
        else 'Other/Standard'
    end as customer_segment
    from rfm_ranked
    order by rfm_total_score desc, recency_days asc;


•'Predictive Modeling: Create a simple model to predict which orders might be late.' 
'You can identify the top factors contributing to late deliveries (e.g., seller state, product category).'

 1. Identify High-Risk Seller States
  
  with sellerlateness as (
    -- 1. Determine lateness status for all delivered orders
    select S.seller_state,
        case
            when O.order_delivered_customer_date > O.order_estimated_delivery_date then 1
            else 0
        end as is_late
    from orders as O
    inner join order_items as OI on O.order_id = OI.order_id
    inner join sellers as S on OI.seller_id = S.seller_id
    where O.order_delivered_customer_date is not null -- only count delivered orders
)
-- 2. Calculate late percentage per state
   select seller_state,count(is_late) as total_deliveries,
    round((sum(is_late) * 100.0) / count(is_late)::numeric, 2) as late_delivery_percentage
   from sellerlateness
   group by 1
   having count(is_late) >= 50 -- Filter out states with low volume
  order by late_delivery_percentage desc
  limit 5; -- Top 5 highest risk seller states


  2. Identify High-Risk Product Categories.

  with categorylateness as (
    -- 1. Determine lateness status for all delivered orders
    select P.product_category,
        case
            when O.order_delivered_customer_date > O.order_estimated_delivery_date then 1
            else 0
        end as is_late
    from orders as O
    inner join order_items as OI on O.order_id = OI.order_id
    inner join products as P on OI.product_id = P.product_id
    where O.order_delivered_customer_date is not null -- only count delivered orders
)
-- 2. Calculate late percentage per category
   select product_category,count(is_late) as total_deliveries,
    round((sum(is_late) * 100.0) / count(is_late)::numeric, 2) as late_delivery_percentage
   from categorylateness
   group by 1
   having count(is_late) >= 100 -- Filter out categories with low volume
   order by late_delivery_percentage desc
   limit 5; -- Top 5 highest risk product categories
