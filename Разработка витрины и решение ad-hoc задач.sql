/* Проект «Разработка витрины и решение ad-hoc задач»
 * Цель проекта: подготовка витрины данных маркетплейса
 * и решение четырех ad hoc задач на её основе
 * 
 * Автор: Некрасова Дарья Михайловна
 * Дата: 24.09.2025
*/

/* Часть 1. Разработка витрины данных
*/
CREATE TABLE product_user_features AS
WITH tabl1 AS (
	SELECT DISTINCT order_id, 
			payment_type AS first_payment_type,
			payment_installments, 
		 	payment_type,
		 	payment_sequential
	FROM ds_ecom.order_payments
	ORDER BY order_id, payment_sequential),
tabl2 AS (
	SELECT user_id,
			region,
			order_id,
		 	order_status,
	 	 	MAX(payment_installments) AS num_of_installments,
         	first_payment_type,
         	MAX(CASE WHEN payment_type = 'промокод' THEN 1 ELSE 0 END) AS paid_with_promo
    FROM ds_ecom.users AS u
	JOIN ds_ecom.orders AS o USING(buyer_id)
	LEFT JOIN tabl1 AS t1 USING(order_id)
	GROUP BY user_id, region, order_id, order_status, first_payment_type),
tabl3 AS (
	SELECT order_id,
		 	SUM(price + delivery_cost) AS total_order_cost
	FROM ds_ecom.users AS u
	JOIN ds_ecom.orders AS o USING(buyer_id)
	LEFT JOIN ds_ecom.order_items AS oi USING(order_id)
	WHERE order_status = 'Доставлено'
	GROUP BY order_id),
tabl4 AS (
	SELECT order_id,
           AVG(CASE WHEN review_score BETWEEN 1 AND 5 THEN review_score                       
                   WHEN review_score BETWEEN 6 AND 50 THEN review_score / 10 
               END) AS review_score
    FROM ds_ecom.order_reviews AS o_r
    GROUP BY order_id),
tabl5 AS (
	SELECT * 
	FROM tabl2
	LEFT JOIN tabl3 AS t3 USING(order_id)
	LEFT JOIN tabl4 AS t4 USING(order_id)
	WHERE order_status IN ('Доставлено', 'Отменено')
),
tabl6 AS (
	SELECT region
	FROM ds_ecom.users AS u
	JOIN ds_ecom.orders AS o USING(buyer_id)
	GROUP BY region 
	ORDER BY COUNT(order_id) DESC 
	LIMIT 3),
tabl7 AS (
	SELECT user_id,
		 	region,
		 	COUNT(order_id) AS total_orders,
		 	MIN(order_purchase_ts) AS first_order_ts,
		 	MAX(order_purchase_ts) AS last_order_ts,
		 	MAX(order_purchase_ts) - MIN(order_purchase_ts) AS lifetime,
		 	COALESCE(COUNT(order_id) FILTER (WHERE order_status = 'Отменено'),0) AS num_canceled_orders,
		 	ROUND(COALESCE(COUNT(order_id) FILTER (WHERE order_status = 'Отменено'),0) / NULLIF(COUNT(order_id)::numeric, 0) ,4) AS canceled_orders_ratio
	FROM ds_ecom.users AS u
	JOIN ds_ecom.orders AS o USING(buyer_id)
	WHERE region IN (SELECT region FROM tabl6) AND order_status IN ('Доставлено', 'Отменено')
	GROUP BY user_id, region),
tabl8 AS (
SELECT t7.user_id,
		t7.region,
		first_order_ts,
		last_order_ts,
		lifetime,
		total_orders,
		ROUND(AVG(review_score), 3) AS avg_order_rating,
		COUNT(review_score) AS num_orders_with_rating,
		COALESCE(COUNT(order_id) FILTER (WHERE order_status = 'Отменено'), 0) AS num_canceled_orders,
		ROUND(COALESCE(COUNT(order_id) FILTER (WHERE order_status = 'Отменено'), 0) / NULLIF(COUNT(order_id)::numeric, 0) ,4) AS canceled_orders_ratio,
		SUM(total_order_cost) AS total_order_costs,
		ROUND(AVG(total_order_cost), 3) AS avg_order_cost,
		COALESCE(COUNT(DISTINCT order_id) FILTER(WHERE num_of_installments > 1)) AS num_installment_orders,
		SUM(paid_with_promo) AS num_orders_with_promo,
		MAX(CASE WHEN first_payment_type = 'денежный перевод' THEN 1 ELSE 0 END) AS used_money_transfer,
		MAX(CASE WHEN num_of_installments > 1 THEN 1 ELSE 0 END) AS used_installments,
		MAX(CASE WHEN order_status = 'Отменено' THEN 1 ELSE 0 END) AS used_cancel
	FROM tabl7 AS t7
	LEFT JOIN tabl5 AS t5 ON t7.user_id = t5.user_id AND t7.region = t5.region
	GROUP BY t7.user_id, t7.region, first_order_ts, last_order_ts, lifetime, total_orders
	ORDER BY total_orders DESC)
SELECT *
FROM tabl8;

/* Часть 2. Решение ad hoc задач
*/

/* Задача 1. Сегментация пользователей 
 * Разделим пользователей на группы по количеству совершённых ими заказов.
 * Подсчитаем для каждой группы общее количество пользователей,
 * среднее количество заказов, среднюю стоимость заказа.
 * 
 * Выделим такие сегменты:
 * - 1 заказ — сегмент 1 заказ
 * - от 2 до 5 заказов — сегмент 2-5 заказов
 * - от 6 до 10 заказов — сегмент 6-10 заказов
 * - 11 и более заказов — сегмент 11 и более заказов
*/

WITH segmentacia AS (
	SELECT *,
		CASE WHEN total_orders = 1 THEN '1 заказ'
			WHEN total_orders BETWEEN 2 AND 5 THEN '2-5 заказов'
			WHEN total_orders BETWEEN 6 AND 10 THEN '6-10 заказов'
			WHEN total_orders >= 11 THEN '11 и более заказов'
		END AS segment
	FROM ds_ecom.product_user_features)
SELECT segment,
		COUNT(user_id) AS kol_polz,
		ROUND(AVG(total_orders)::NUMERIC, 3) AS sred_kol_zak,
		ROUND(AVG(total_order_costs)::NUMERIC, 3) AS sred_stoim_zak
FROM segmentacia
GROUP BY segment
ORDER BY kol_polz DESC;

/* Выводы по результатам задачи 1:
 * Большинство пользователей (60502 человека) совершают по одному заказу со средней стоимостю 3323,478. Далее совершают второй и последующие заказы гораздо меньшее количество 
 * человек: от 2 до 5 заказов сделали 1934 пользователей (при этом среднее количество заказов стремится к нижней границе диапазона и равняется 2,091, но средний чек возрастает 
 * до 6395,11), от 6 до 10 заказов сделало всего 5 человек (среднее количество заказов 7 при средней стоимости 19387), 11 и более заказов оформил всего 1 человек 
 * (на его счету 15 заказов со средней стоимостью 18672). Получается, что большинтсво клиентов, оформивших заказ в первый раз, больше не возвращаются за покупками. Нужна 
 * система мотивации для пользователей из сегмента "1 заказ". Также стоит поощрить самого ярого покупателя из сегмента "11 и более заказов". В целом наблюдается тенденция при 
 * переходе из одного сегмента в другой: количество пользователей уменьшается, но возрастает среднее количество заказов и их средняя стоимость. 
*/



/* Задача 2. Ранжирование пользователей 
 * Отсортируем пользователей, сделавших 3 заказа и более, по убыванию среднего чека покупки.  
 * Вывелим 15 пользователей с самым большим средним чеком среди указанной группы.
*/

SELECT *
FROM ds_ecom.product_user_features
WHERE total_orders >= 3
ORDER BY avg_order_cost DESC 
LIMIT 15;

/* Выводы по результатам задачи 2:
 * 9 пользователей из Москвы, 4 из Санкт-Петербурга и 2 из Новосибирской области попали в указанную группу. Самый большой средний чек 14716,67. Самый маленький - 5526,67. 
 * Средний рейтинг заказа товара у пользователей группы почти у всех равен 4 или больше 4. Все пользователи группы
 * надежные: они ни разу не отменяли свои заказы. 13 клиентов хотя бы раз оформляли свои заказы в рассрочку.
*/



/* Задача 3. Статистика по регионам. 
 * Для каждого региона подсчитаем:
 * - общее число клиентов и заказов;
 * - среднюю стоимость одного заказа;
 * - долю заказов, которые были куплены в рассрочку;
 * - долю заказов, которые были куплены с использованием промокодов;
 * - долю пользователей, совершивших отмену заказа хотя бы один раз.
*/

SELECT region,
	COUNT(user_id) AS vsego_klientov,
	SUM(total_orders) AS vsego_zakazov,
	ROUND(AVG(total_order_costs)::NUMERIC, 3) AS sred_stoim_odn_zak,
	ROUND((SUM(num_installment_orders) / SUM(total_orders)::NUMERIC), 3) AS dolya_v_rassroch,
	ROUND((SUM(num_orders_with_promo) / SUM(total_orders)::NUMERIC), 3) AS dolya_s_promokodom,
	ROUND((SUM(used_cancel) / COUNT(user_id)::NUMERIC), 3) AS dolya_otmen
FROM ds_ecom.product_user_features
GROUP BY region

/* Выводы по результатам задачи 3:
 * Больше всего клиентов из Москвы (39404). Они же оформляют самое большое количество заказов (40765). При этом в Москве самая низкая средняя стоимость одного заказа (3166,978). 
 * На Москву приходится самая большая доля отмен заказов (0,006). На Новосибирскую область - самая маленькая доля отмен (0,004). 
 * В Новосибирской области и Санкт-Петербурге общее количество клиентов, общее количество заказов и средняя стоимость одного заказа примерно равны. 
 * Примерно половина клиентов в каждом регионе пользовалась рассрочкой. Меньше всего в Москве. Санкт-Петербург лидирует по доле совершаемых заказов с промокодом (0,042). 
 * Этот показатель у Москвы и Новосибирской области примерно одинаковый (0,037).
*/



/* Задача 4. Активность пользователей по первому месяцу заказа в 2023 году
 * Разобьем пользователей на группы в зависимости от того, в какой месяц 2023 года они совершили первый заказ.
 * Для каждой группы посчитаем:
 * - общее количество клиентов, число заказов и среднюю стоимость одного заказа;
 * - средний рейтинг заказа;
 * - долю пользователей, использующих денежные переводы при оплате;
 * - среднюю продолжительность активности пользователя.
*/

WITH tabl1 AS (SELECT *,
	CASE WHEN mes_perv_zak = '2023-01-01'::date THEN 1
		WHEN mes_perv_zak = '2023-02-01'::date THEN 2
		WHEN mes_perv_zak = '2023-03-01'::date THEN 3
		WHEN mes_perv_zak = '2023-04-01'::date THEN 4
		WHEN mes_perv_zak = '2023-05-01'::date THEN 5
		WHEN mes_perv_zak = '2023-06-01'::date THEN 6
		WHEN mes_perv_zak = '2023-07-01'::date THEN 7
		WHEN mes_perv_zak = '2023-08-01'::date THEN 8
		WHEN mes_perv_zak = '2023-09-01'::date THEN 9
		WHEN mes_perv_zak = '2023-10-01'::date THEN 10
		WHEN mes_perv_zak = '2023-11-01'::date THEN 11
		WHEN mes_perv_zak = '2023-12-01'::date THEN 12
		ELSE 0
	END AS gruppa
FROM (SELECT *, 
	DATE_TRUNC('month', first_order_ts)::date AS mes_perv_zak
	FROM ds_ecom.product_user_features) AS tabl)
SELECT gruppa, 
	COUNT(user_id) AS  vcego_klientov,
	SUM(total_orders)  AS vsego_zakazov,
	ROUND(AVG(total_order_costs)::NUMERIC, 3) AS sred_stoim_zak,
	ROUND(AVG(avg_order_rating)::NUMERIC, 3) AS sred_raiting_zak,
	ROUND(SUM(used_money_transfer) / COUNT(user_id)::NUMERIC, 3) AS dolya_perevodov,
	AVG(lifetime) AS sred_prodol_activ
FROM tabl1
WHERE gruppa <> 0
GROUP BY gruppa
ORDER BY gruppa;
/* Выводы по результатам задачи 4:
 * За первый месяц 2023 наблюдается самое маленькое количество клиентов и общее количество заказов. Возможно, это связано с тем, что пользователи восстанавливали свое финансовое 
 * положение после новогодних праздников и не совершали лишних покупок. В течение всего 2023 года виден рост числа клиентов и увеличение количества заказов. 
 * При этом уменьшается среднее время между первым и последним заказом клиента. Наверное, это связано с тем, что в течение года появлялось все больше клиентов, совершивших
 * ровно один заказ. Средний рейтинг заказов в каждом месяце выше 4 целых. Средняя стоимость заказа в каждом месяце примерно одинаковая, ее значение колеблется в районе 3000. 
 * Каждый месяц 20% пользователей оплачивают покупки денежным переводом.
 */
 