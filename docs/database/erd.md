# ERD – Fealen Delivery

> **Tài liệu TỰ SINH** từ MySQL đã migrate bởi `database/scripts/generate_docs.py` – không sửa tay. Quan hệ và cardinality được đọc trực tiếp từ Foreign Key/UNIQUE thật nên luôn khớp `schema.sql`.

Tổng số: **49 bảng**, **90 khóa ngoại**.

## Cách đọc ký hiệu

| Ký hiệu | Ý nghĩa |
|---|---|
| `\|\|--o{` | Một – nhiều, **bắt buộc** có cha (FK `NOT NULL`) |
| `\|o--o{` | Một – nhiều, cha **tùy chọn** (FK cho phép `NULL`) |
| `\|\|--o\|` | Một – một (FK có `UNIQUE`/là khóa chính) |
| `PK` / `FK` / `UK` | Khóa chính / Khóa ngoại / Ràng buộc duy nhất (cột đơn) |

Nhãn trên đường nối là **tên cột FK** nằm ở bảng con.

## 1. Tổng quan toàn hệ thống

Chỉ hiển thị cột khóa (PK/FK/UK). Các FK “người thực hiện/người duyệt” (`approved_by`, `reviewed_by`, `actor_user_id`, `created_by`, `assigned_by`, `collected_by`...) **không vẽ** ở sơ đồ này cho đỡ rối; chúng có trong sơ đồ từng nhóm và trong [từ điển dữ liệu](data-dictionary.md).

```mermaid
erDiagram
    activity_logs {
        bigint id PK
        bigint actor_user_id FK
    }
    cart_items {
        bigint id PK
        bigint cart_id FK
        bigint food_id FK
    }
    carts {
        bigint id PK
        bigint user_id FK,UK
        bigint restaurant_id FK
    }
    categories {
        bigint id PK
        bigint restaurant_id FK
        bigint image_asset_id FK
    }
    coupon_usages {
        bigint id PK
        bigint coupon_id FK
        bigint user_id FK
        bigint order_id FK,UK
    }
    coupons {
        bigint id PK
        varchar code UK
        bigint restaurant_id FK
        bigint created_by FK
    }
    deliveries {
        bigint id PK
        bigint order_id FK
        bigint shipper_id FK
        bigint return_confirmed_by FK
    }
    delivery_assignment_attempts {
        bigint id PK
        bigint delivery_id FK
        bigint shipper_id FK
        bigint assigned_by_user_id FK
    }
    delivery_status_history {
        bigint id PK
        bigint delivery_id FK
        bigint shipper_id FK
        bigint actor_user_id FK
    }
    delivery_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    favorites {
        bigint user_id PK,FK
        bigint food_id PK,FK
    }
    fee_configs {
        bigint id PK
        bigint restaurant_id FK
        bigint created_by FK
        bigint activated_by FK
    }
    food_images {
        bigint id PK
        bigint food_id FK
        bigint asset_id FK
    }
    foods {
        bigint id PK
        bigint restaurant_id FK
        bigint category_id FK
        bigint image_asset_id FK
    }
    media_assets {
        bigint id PK
        bigint owner_user_id FK
    }
    notifications {
        bigint id PK
        bigint user_id FK
    }
    order_items {
        bigint id PK
        bigint order_id FK
        bigint food_id FK
    }
    order_status_history {
        bigint id PK
        bigint order_id FK
        bigint actor_user_id FK
    }
    order_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    orders {
        bigint id PK
        varchar order_code UK
        bigint customer_id FK
        bigint restaurant_id FK
        bigint address_id FK
        bigint coupon_id FK
        bigint fee_config_id FK
    }
    payment_methods {
        bigint id PK
        varchar code UK
    }
    payment_refund_history {
        bigint id PK
        bigint refund_id FK
        bigint actor_user_id FK
    }
    payment_refunds {
        bigint id PK
        bigint payment_id FK
        varchar request_reference UK
        bigint requested_by FK
        bigint reviewed_by FK
        bigint transaction_id FK
        bigint processed_by FK
    }
    payment_status_history {
        bigint id PK
        bigint payment_id FK
        bigint actor_user_id FK
    }
    payment_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    payment_transactions {
        bigint id PK
        bigint payment_id FK
        varchar request_reference UK
    }
    payment_webhook_events {
        bigint id PK
    }
    payments {
        bigint id PK
        bigint order_id FK,UK
        bigint method_id FK
        varchar provider_order_code UK
        bigint collected_by FK
    }
    permissions {
        bigint id PK
        varchar code UK
    }
    realtime_events {
        bigint id PK
        bigint order_id FK
    }
    refresh_tokens {
        bigint id PK
        bigint user_id FK
        char token_hash UK
        bigint replaced_by_id FK
    }
    refund_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    restaurant_documents {
        bigint id PK
        bigint restaurant_id FK
        bigint asset_id FK
        bigint reviewed_by FK
    }
    restaurant_members {
        bigint restaurant_id PK,FK
        bigint user_id PK,FK
    }
    restaurants {
        bigint id PK
        bigint logo_asset_id FK
        bigint cover_asset_id FK
        bigint approved_by FK
    }
    review_items {
        bigint id PK
        bigint review_id FK
        bigint order_item_id FK,UK
        bigint food_id FK
    }
    reviews {
        bigint id PK
        bigint order_id FK,UK
        bigint customer_id FK
        bigint restaurant_id FK
        bigint shipper_id FK
    }
    role_permissions {
        bigint role_id PK,FK
        bigint permission_id PK,FK
    }
    roles {
        bigint id PK
        varchar code UK
    }
    shipper_current_locations {
        bigint shipper_id PK,FK
    }
    shipper_documents {
        bigint id PK
        bigint shipper_id FK
        bigint asset_id FK
        bigint reviewed_by FK
    }
    shipper_location_history {
        bigint id PK
        bigint shipper_id FK
        bigint order_id FK
    }
    shipper_profiles {
        bigint user_id PK,FK
        bigint reviewed_by FK
    }
    system_counters {
        varchar counter_key PK
    }
    system_settings {
        varchar setting_key PK
        bigint updated_by FK
    }
    user_addresses {
        bigint id PK
        bigint user_id FK
    }
    user_roles {
        bigint user_id PK,FK
        bigint role_id PK,FK
        bigint assigned_by FK
    }
    users {
        bigint id PK
        varchar email UK
        varchar phone UK
        bigint avatar_asset_id FK
    }
    verification_tokens {
        bigint id PK
        bigint user_id FK
    }
    carts ||--o{ cart_items : "cart_id"
    foods ||--o{ cart_items : "food_id"
    restaurants |o--o{ carts : "restaurant_id"
    users ||--o| carts : "user_id"
    media_assets |o--o{ categories : "image_asset_id"
    restaurants |o--o{ categories : "restaurant_id"
    coupons ||--o{ coupon_usages : "coupon_id"
    orders ||--o| coupon_usages : "order_id"
    users ||--o{ coupon_usages : "user_id"
    restaurants |o--o{ coupons : "restaurant_id"
    orders ||--o{ deliveries : "order_id"
    users |o--o{ deliveries : "return_confirmed_by"
    shipper_profiles |o--o{ deliveries : "shipper_id"
    users |o--o{ delivery_assignment_attempts : "assigned_by_user_id"
    deliveries ||--o{ delivery_assignment_attempts : "delivery_id"
    shipper_profiles ||--o{ delivery_assignment_attempts : "shipper_id"
    deliveries ||--o{ delivery_status_history : "delivery_id"
    shipper_profiles |o--o{ delivery_status_history : "shipper_id"
    foods ||--o{ favorites : "food_id"
    users ||--o{ favorites : "user_id"
    users |o--o{ fee_configs : "activated_by"
    restaurants |o--o{ fee_configs : "restaurant_id"
    media_assets |o--o{ food_images : "asset_id"
    foods ||--o{ food_images : "food_id"
    categories ||--o{ foods : "category_id"
    media_assets |o--o{ foods : "image_asset_id"
    restaurants ||--o{ foods : "restaurant_id"
    users |o--o{ media_assets : "owner_user_id"
    users ||--o{ notifications : "user_id"
    foods |o--o{ order_items : "food_id"
    orders ||--o{ order_items : "order_id"
    orders ||--o{ order_status_history : "order_id"
    user_addresses |o--o{ orders : "address_id"
    coupons |o--o{ orders : "coupon_id"
    users ||--o{ orders : "customer_id"
    fee_configs |o--o{ orders : "fee_config_id"
    restaurants ||--o{ orders : "restaurant_id"
    payment_refunds ||--o{ payment_refund_history : "refund_id"
    payments ||--o{ payment_refunds : "payment_id"
    users |o--o{ payment_refunds : "processed_by"
    users |o--o{ payment_refunds : "requested_by"
    payment_transactions |o--o{ payment_refunds : "transaction_id"
    payments ||--o{ payment_status_history : "payment_id"
    payments ||--o{ payment_transactions : "payment_id"
    payment_methods ||--o{ payments : "method_id"
    orders ||--o| payments : "order_id"
    orders ||--o{ realtime_events : "order_id"
    refresh_tokens |o--o{ refresh_tokens : "replaced_by_id"
    users ||--o{ refresh_tokens : "user_id"
    media_assets |o--o{ restaurant_documents : "asset_id"
    restaurants ||--o{ restaurant_documents : "restaurant_id"
    restaurants ||--o{ restaurant_members : "restaurant_id"
    users ||--o{ restaurant_members : "user_id"
    media_assets |o--o{ restaurants : "cover_asset_id"
    media_assets |o--o{ restaurants : "logo_asset_id"
    foods |o--o{ review_items : "food_id"
    order_items ||--o| review_items : "order_item_id"
    reviews ||--o{ review_items : "review_id"
    users ||--o{ reviews : "customer_id"
    orders ||--o| reviews : "order_id"
    restaurants ||--o{ reviews : "restaurant_id"
    shipper_profiles |o--o{ reviews : "shipper_id"
    permissions ||--o{ role_permissions : "permission_id"
    roles ||--o{ role_permissions : "role_id"
    shipper_profiles ||--o| shipper_current_locations : "shipper_id"
    media_assets |o--o{ shipper_documents : "asset_id"
    shipper_profiles ||--o{ shipper_documents : "shipper_id"
    orders |o--o{ shipper_location_history : "order_id"
    shipper_profiles ||--o{ shipper_location_history : "shipper_id"
    users ||--o| shipper_profiles : "user_id"
    users ||--o{ user_addresses : "user_id"
    roles ||--o{ user_roles : "role_id"
    users ||--o{ user_roles : "user_id"
    media_assets |o--o{ users : "avatar_asset_id"
    users ||--o{ verification_tokens : "user_id"
```

## 2. Identity & Auth

Tài khoản, vai trò, phiên đăng nhập, cấu hình hệ thống.

```mermaid
erDiagram
    roles {
        bigint id PK
        varchar code UK
        varchar name
        datetime created_at
    }
    users {
        bigint id PK
        varchar full_name
        varchar email UK
        varchar phone UK
        varchar password_hash
        varchar avatar_url
        bigint avatar_asset_id FK
        enum status
        varchar status_reason
        datetime email_verified_at
        datetime phone_verified_at
        smallint failed_login_count
        datetime locked_until
        datetime last_login_at
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    user_roles {
        bigint user_id PK,FK
        bigint role_id PK,FK
        bigint assigned_by FK
        datetime assigned_at
    }
    permissions {
        bigint id PK
        varchar code UK
        varchar module
        varchar description
    }
    role_permissions {
        bigint role_id PK,FK
        bigint permission_id PK,FK
    }
    refresh_tokens {
        bigint id PK
        bigint user_id FK
        char family_id
        enum client_app
        char token_hash UK
        varchar device_name
        varchar ip_address
        varchar user_agent
        datetime expires_at
        datetime last_used_at
        datetime revoked_at
        enum revoke_reason
        bigint replaced_by_id FK
        datetime created_at
    }
    verification_tokens {
        bigint id PK
        bigint user_id FK
        enum purpose
        varchar target_email
        char code_hash
        char code_salt
        tinyint attempt_count
        tinyint max_attempts
        datetime expires_at
        enum send_status
        datetime sent_at
        varchar send_error
        datetime consumed_at
        datetime invalidated_at
        varchar requested_ip
        datetime created_at
    }
    system_settings {
        varchar setting_key PK
        varchar setting_value
        enum value_type
        varchar description
        bigint updated_by FK
        datetime updated_at
    }
    system_counters {
        varchar counter_key PK
        bigint counter_value
        varchar description
        datetime updated_at
    }
    users |o--o{ activity_logs : "actor_user_id"
    users ||--o| carts : "user_id"
    users ||--o{ coupon_usages : "user_id"
    users |o--o{ coupons : "created_by"
    users |o--o{ deliveries : "return_confirmed_by"
    users |o--o{ delivery_assignment_attempts : "assigned_by_user_id"
    users |o--o{ delivery_status_history : "actor_user_id"
    users ||--o{ favorites : "user_id"
    users |o--o{ fee_configs : "activated_by"
    users |o--o{ fee_configs : "created_by"
    users |o--o{ media_assets : "owner_user_id"
    users ||--o{ notifications : "user_id"
    users |o--o{ order_status_history : "actor_user_id"
    users ||--o{ orders : "customer_id"
    users |o--o{ payment_refund_history : "actor_user_id"
    users |o--o{ payment_refunds : "processed_by"
    users |o--o{ payment_refunds : "requested_by"
    users |o--o{ payment_refunds : "reviewed_by"
    users |o--o{ payment_status_history : "actor_user_id"
    users |o--o{ payments : "collected_by"
    refresh_tokens |o--o{ refresh_tokens : "replaced_by_id"
    users ||--o{ refresh_tokens : "user_id"
    users |o--o{ restaurant_documents : "reviewed_by"
    users ||--o{ restaurant_members : "user_id"
    users |o--o{ restaurants : "approved_by"
    users ||--o{ reviews : "customer_id"
    permissions ||--o{ role_permissions : "permission_id"
    roles ||--o{ role_permissions : "role_id"
    users |o--o{ shipper_documents : "reviewed_by"
    users |o--o{ shipper_profiles : "reviewed_by"
    users ||--o| shipper_profiles : "user_id"
    users |o--o{ system_settings : "updated_by"
    users ||--o{ user_addresses : "user_id"
    users |o--o{ user_roles : "assigned_by"
    roles ||--o{ user_roles : "role_id"
    users ||--o{ user_roles : "user_id"
    media_assets |o--o{ users : "avatar_asset_id"
    users ||--o{ verification_tokens : "user_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `activity_logs`, `carts`, `coupon_usages`, `coupons`, `deliveries`, `delivery_assignment_attempts`, `delivery_status_history`, `favorites`, `fee_configs`, `media_assets`, `notifications`, `order_status_history`, `orders`, `payment_refund_history`, `payment_refunds`, `payment_status_history`, `payments`, `restaurant_documents`, `restaurant_members`, `restaurants`, `reviews`, `shipper_documents`, `shipper_profiles`, `user_addresses`.*

## 3. Restaurant & Catalog

Nhà hàng, nhân sự, hồ sơ pháp lý, danh mục, món ăn.

```mermaid
erDiagram
    restaurants {
        bigint id PK
        varchar name
        text description
        varchar phone
        varchar email
        varchar logo_url
        bigint logo_asset_id FK
        varchar cover_url
        bigint cover_asset_id FK
        varchar address_line
        varchar ward
        varchar district
        varchar city
        decimal latitude
        decimal longitude
        time opening_time
        time closing_time
        decimal min_order_amount
        tinyint is_accepting_orders
        datetime accepting_updated_at
        enum status
        varchar status_reason
        bigint approved_by FK
        datetime approved_at
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    restaurant_members {
        bigint restaurant_id PK,FK
        bigint user_id PK,FK
        enum member_role
        enum status
        datetime created_at
    }
    restaurant_documents {
        bigint id PK
        bigint restaurant_id FK
        enum doc_type
        varchar file_url
        bigint asset_id FK
        enum status
        bigint reviewed_by FK
        datetime reviewed_at
        varchar review_note
        datetime created_at
        datetime updated_at
    }
    categories {
        bigint id PK
        bigint restaurant_id FK
        varchar name
        varchar description
        varchar image_url
        bigint image_asset_id FK
        int sort_order
        tinyint is_active
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    foods {
        bigint id PK
        bigint restaurant_id FK
        bigint category_id FK
        varchar name
        text description
        decimal price
        varchar image_url
        bigint image_asset_id FK
        tinyint is_available
        smallint preparation_minutes
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    food_images {
        bigint id PK
        bigint food_id FK
        varchar image_url
        bigint asset_id FK
        int sort_order
        datetime created_at
    }
    foods ||--o{ cart_items : "food_id"
    restaurants |o--o{ carts : "restaurant_id"
    media_assets |o--o{ categories : "image_asset_id"
    restaurants |o--o{ categories : "restaurant_id"
    restaurants |o--o{ coupons : "restaurant_id"
    foods ||--o{ favorites : "food_id"
    restaurants |o--o{ fee_configs : "restaurant_id"
    media_assets |o--o{ food_images : "asset_id"
    foods ||--o{ food_images : "food_id"
    categories ||--o{ foods : "category_id"
    media_assets |o--o{ foods : "image_asset_id"
    restaurants ||--o{ foods : "restaurant_id"
    foods |o--o{ order_items : "food_id"
    restaurants ||--o{ orders : "restaurant_id"
    media_assets |o--o{ restaurant_documents : "asset_id"
    restaurants ||--o{ restaurant_documents : "restaurant_id"
    users |o--o{ restaurant_documents : "reviewed_by"
    restaurants ||--o{ restaurant_members : "restaurant_id"
    users ||--o{ restaurant_members : "user_id"
    users |o--o{ restaurants : "approved_by"
    media_assets |o--o{ restaurants : "cover_asset_id"
    media_assets |o--o{ restaurants : "logo_asset_id"
    foods |o--o{ review_items : "food_id"
    restaurants ||--o{ reviews : "restaurant_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `cart_items`, `carts`, `coupons`, `favorites`, `fee_configs`, `media_assets`, `order_items`, `orders`, `review_items`, `reviews`, `users`.*

## 4. Customer

Địa chỉ giao hàng, giỏ hàng, món yêu thích.

```mermaid
erDiagram
    user_addresses {
        bigint id PK
        bigint user_id FK
        varchar label
        varchar recipient_name
        varchar recipient_phone
        varchar address_line
        varchar ward
        varchar district
        varchar city
        decimal latitude
        decimal longitude
        varchar delivery_note
        tinyint is_default
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    carts {
        bigint id PK
        bigint user_id FK,UK
        bigint restaurant_id FK
        datetime updated_at
    }
    cart_items {
        bigint id PK
        bigint cart_id FK
        bigint food_id FK
        smallint quantity
        varchar note
        datetime created_at
        datetime updated_at
    }
    favorites {
        bigint user_id PK,FK
        bigint food_id PK,FK
        datetime created_at
    }
    carts ||--o{ cart_items : "cart_id"
    foods ||--o{ cart_items : "food_id"
    restaurants |o--o{ carts : "restaurant_id"
    users ||--o| carts : "user_id"
    foods ||--o{ favorites : "food_id"
    users ||--o{ favorites : "user_id"
    user_addresses |o--o{ orders : "address_id"
    users ||--o{ user_addresses : "user_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `foods`, `orders`, `restaurants`, `users`.*

## 5. Orders & Promotions

Đơn hàng, chi tiết (snapshot tiền, hoa hồng), cấu hình phí, máy trạng thái, lịch sử, khuyến mãi.

```mermaid
erDiagram
    fee_configs {
        bigint id PK
        varchar name
        bigint restaurant_id FK
        varchar formula_code
        decimal delivery_fee_flat
        decimal delivery_fee_per_km
        decimal free_distance_km
        decimal shipper_share_rate
        decimal platform_commission_rate
        enum status
        datetime effective_from
        datetime effective_to
        varchar note
        bigint created_by FK
        bigint activated_by FK
        datetime activated_at
        datetime created_at
        datetime updated_at
    }
    coupons {
        bigint id PK
        varchar code UK
        varchar description
        enum discount_type
        decimal discount_value
        decimal max_discount_amount
        decimal min_order_amount
        bigint restaurant_id FK
        int usage_limit_total
        int usage_limit_per_user
        int used_count
        datetime starts_at
        datetime ends_at
        enum status
        bigint created_by FK
        datetime created_at
        datetime updated_at
    }
    coupon_usages {
        bigint id PK
        bigint coupon_id FK
        bigint user_id FK
        bigint order_id FK,UK
        decimal discount_amount
        enum status
        datetime created_at
        datetime released_at
    }
    orders {
        bigint id PK
        varchar order_code UK
        bigint customer_id FK
        bigint restaurant_id FK
        varchar restaurant_name_snapshot
        bigint address_id FK
        varchar recipient_name
        varchar recipient_phone
        varchar delivery_address_snapshot
        decimal delivery_latitude
        decimal delivery_longitude
        decimal distance_km
        enum distance_source
        bigint coupon_id FK
        bigint fee_config_id FK
        varchar fee_formula_code
        decimal subtotal
        decimal delivery_fee
        decimal discount_amount
        decimal total_amount
        decimal platform_commission_rate
        decimal platform_commission
        decimal restaurant_payout
        decimal shipper_share_rate
        decimal shipper_payout
        varchar note
        enum status
        enum cancel_actor
        varchar cancellation_reason
        varchar idempotency_key
        datetime placed_at
        datetime confirm_deadline_at
        datetime confirmed_at
        datetime completed_at
        datetime updated_at
    }
    order_items {
        bigint id PK
        bigint order_id FK
        bigint food_id FK
        varchar food_name_snapshot
        varchar food_image_snapshot
        decimal unit_price
        smallint quantity
        decimal line_total
        varchar note
    }
    order_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    order_status_history {
        bigint id PK
        bigint order_id FK
        enum old_status
        enum new_status
        bigint actor_user_id FK
        enum actor_role
        varchar note
        datetime created_at
    }
    coupons ||--o{ coupon_usages : "coupon_id"
    orders ||--o| coupon_usages : "order_id"
    users ||--o{ coupon_usages : "user_id"
    users |o--o{ coupons : "created_by"
    restaurants |o--o{ coupons : "restaurant_id"
    orders ||--o{ deliveries : "order_id"
    users |o--o{ fee_configs : "activated_by"
    users |o--o{ fee_configs : "created_by"
    restaurants |o--o{ fee_configs : "restaurant_id"
    foods |o--o{ order_items : "food_id"
    orders ||--o{ order_items : "order_id"
    orders ||--o{ order_status_history : "order_id"
    users |o--o{ order_status_history : "actor_user_id"
    user_addresses |o--o{ orders : "address_id"
    coupons |o--o{ orders : "coupon_id"
    users ||--o{ orders : "customer_id"
    fee_configs |o--o{ orders : "fee_config_id"
    restaurants ||--o{ orders : "restaurant_id"
    orders ||--o| payments : "order_id"
    orders ||--o{ realtime_events : "order_id"
    order_items ||--o| review_items : "order_item_id"
    orders ||--o| reviews : "order_id"
    orders |o--o{ shipper_location_history : "order_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `deliveries`, `foods`, `payments`, `realtime_events`, `restaurants`, `review_items`, `reviews`, `shipper_location_history`, `user_addresses`, `users`.*

## 6. Delivery

Hồ sơ shipper, giao hàng, phân công, lịch sử, vị trí (tùy chọn).

```mermaid
erDiagram
    shipper_profiles {
        bigint user_id PK,FK
        enum vehicle_type
        varchar vehicle_plate
        tinyint max_concurrent_deliveries
        tinyint is_available
        enum verification_status
        varchar verification_note
        bigint reviewed_by FK
        datetime reviewed_at
        datetime created_at
        datetime updated_at
    }
    shipper_documents {
        bigint id PK
        bigint shipper_id FK
        enum doc_type
        varchar file_url
        bigint asset_id FK
        enum status
        bigint reviewed_by FK
        datetime reviewed_at
        varchar review_note
        datetime created_at
        datetime updated_at
    }
    deliveries {
        bigint id PK
        bigint order_id FK
        tinyint attempt_no
        bigint shipper_id FK
        tinyint slot_no
        enum status
        decimal shipper_earning
        datetime assigned_at
        datetime accepted_at
        datetime picked_up_at
        datetime delivered_at
        datetime failed_at
        datetime returned_at
        bigint return_confirmed_by FK
        varchar failure_reason
        varchar return_note
        datetime created_at
        datetime updated_at
    }
    delivery_assignment_attempts {
        bigint id PK
        bigint delivery_id FK
        bigint shipper_id FK
        enum status
        enum offered_by
        bigint assigned_by_user_id FK
        varchar strategy
        datetime offered_at
        datetime expires_at
        datetime responded_at
        varchar reject_reason
        varchar note
    }
    delivery_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    delivery_status_history {
        bigint id PK
        bigint delivery_id FK
        bigint shipper_id FK
        enum old_status
        enum new_status
        bigint actor_user_id FK
        enum actor_role
        varchar note
        datetime created_at
    }
    shipper_current_locations {
        bigint shipper_id PK,FK
        decimal latitude
        decimal longitude
        smallint heading
        decimal speed_kmh
        datetime recorded_at
    }
    shipper_location_history {
        bigint id PK
        bigint shipper_id FK
        bigint order_id FK
        decimal latitude
        decimal longitude
        datetime recorded_at
    }
    orders ||--o{ deliveries : "order_id"
    users |o--o{ deliveries : "return_confirmed_by"
    shipper_profiles |o--o{ deliveries : "shipper_id"
    users |o--o{ delivery_assignment_attempts : "assigned_by_user_id"
    deliveries ||--o{ delivery_assignment_attempts : "delivery_id"
    shipper_profiles ||--o{ delivery_assignment_attempts : "shipper_id"
    users |o--o{ delivery_status_history : "actor_user_id"
    deliveries ||--o{ delivery_status_history : "delivery_id"
    shipper_profiles |o--o{ delivery_status_history : "shipper_id"
    shipper_profiles |o--o{ reviews : "shipper_id"
    shipper_profiles ||--o| shipper_current_locations : "shipper_id"
    media_assets |o--o{ shipper_documents : "asset_id"
    users |o--o{ shipper_documents : "reviewed_by"
    shipper_profiles ||--o{ shipper_documents : "shipper_id"
    orders |o--o{ shipper_location_history : "order_id"
    shipper_profiles ||--o{ shipper_location_history : "shipper_id"
    users |o--o{ shipper_profiles : "reviewed_by"
    users ||--o| shipper_profiles : "user_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `media_assets`, `orders`, `reviews`, `users`.*

## 7. Payments

Phương thức (COD, MoMo, PayOS), thanh toán, giao dịch cổng, callback (idempotency), máy trạng thái, hoàn tiền.

```mermaid
erDiagram
    payment_methods {
        bigint id PK
        varchar code UK
        varchar name
        varchar provider
        tinyint is_online
        enum refund_mode
        tinyint is_active
        enum environment
        datetime credentials_verified_at
        int sort_order
        datetime created_at
        datetime updated_at
    }
    payments {
        bigint id PK
        bigint order_id FK,UK
        bigint method_id FK
        decimal amount
        enum status
        decimal refunded_amount
        decimal refund_reserved_amount
        varchar provider_order_code UK
        bigint collected_by FK
        datetime expires_at
        datetime paid_at
        datetime created_at
        datetime updated_at
    }
    payment_transactions {
        bigint id PK
        bigint payment_id FK
        enum type
        varchar provider
        varchar request_reference UK
        varchar provider_transaction_id
        decimal amount
        enum status
        varchar response_code
        varchar response_message
        json raw_response
        varchar payment_url
        varchar deeplink
        text qr_payload
        datetime expires_at
        datetime created_at
        datetime updated_at
    }
    payment_webhook_events {
        bigint id PK
        varchar provider
        varchar event_id
        varchar request_reference
        tinyint signature_valid
        enum process_status
        json payload
        varchar error_message
        datetime received_at
        datetime processed_at
    }
    payment_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    payment_status_history {
        bigint id PK
        bigint payment_id FK
        enum old_status
        enum new_status
        bigint actor_user_id FK
        enum actor_role
        varchar note
        datetime created_at
    }
    payment_refunds {
        bigint id PK
        bigint payment_id FK
        decimal amount
        enum reason_code
        varchar reason_note
        enum status
        enum processing_mode
        varchar request_reference UK
        bigint requested_by FK
        enum requested_by_role
        bigint reviewed_by FK
        datetime reviewed_at
        varchar review_note
        bigint transaction_id FK
        varchar provider_refund_id
        varchar manual_reference
        bigint processed_by FK
        datetime completed_at
        varchar failure_reason
        datetime created_at
        datetime updated_at
    }
    refund_status_transitions {
        enum from_status PK
        enum to_status PK
        enum actor_role PK
    }
    payment_refund_history {
        bigint id PK
        bigint refund_id FK
        enum old_status
        enum new_status
        bigint actor_user_id FK
        enum actor_role
        varchar note
        datetime created_at
    }
    users |o--o{ payment_refund_history : "actor_user_id"
    payment_refunds ||--o{ payment_refund_history : "refund_id"
    payments ||--o{ payment_refunds : "payment_id"
    users |o--o{ payment_refunds : "processed_by"
    users |o--o{ payment_refunds : "requested_by"
    users |o--o{ payment_refunds : "reviewed_by"
    payment_transactions |o--o{ payment_refunds : "transaction_id"
    users |o--o{ payment_status_history : "actor_user_id"
    payments ||--o{ payment_status_history : "payment_id"
    payments ||--o{ payment_transactions : "payment_id"
    users |o--o{ payments : "collected_by"
    payment_methods ||--o{ payments : "method_id"
    orders ||--o| payments : "order_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `orders`, `users`.*

## 8. Reviews

Đánh giá đơn (nhà hàng/shipper) và từng món.

```mermaid
erDiagram
    reviews {
        bigint id PK
        bigint order_id FK,UK
        bigint customer_id FK
        bigint restaurant_id FK
        bigint shipper_id FK
        tinyint restaurant_rating
        tinyint shipper_rating
        varchar comment
        varchar restaurant_reply
        datetime replied_at
        enum status
        datetime created_at
        datetime updated_at
    }
    review_items {
        bigint id PK
        bigint review_id FK
        bigint order_item_id FK,UK
        bigint food_id FK
        tinyint rating
        varchar comment
        datetime created_at
    }
    foods |o--o{ review_items : "food_id"
    order_items ||--o| review_items : "order_item_id"
    reviews ||--o{ review_items : "review_id"
    users ||--o{ reviews : "customer_id"
    orders ||--o| reviews : "order_id"
    restaurants ||--o{ reviews : "restaurant_id"
    shipper_profiles |o--o{ reviews : "shipper_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `foods`, `order_items`, `orders`, `restaurants`, `shipper_profiles`, `users`.*

## 9. Platform

Thông báo, outbox realtime, nhật ký hoạt động, metadata file (Cloudinary/Object Storage).

```mermaid
erDiagram
    notifications {
        bigint id PK
        bigint user_id FK
        varchar type
        varchar title
        varchar body
        json data
        datetime read_at
        datetime created_at
    }
    realtime_events {
        bigint id PK
        varchar event_type
        bigint order_id FK
        json payload
        datetime created_at
        datetime published_at
    }
    activity_logs {
        bigint id PK
        bigint actor_user_id FK
        varchar actor_role
        varchar action
        varchar entity_type
        bigint entity_id
        varchar ip_address
        varchar user_agent
        json before_data
        json after_data
        datetime created_at
    }
    media_assets {
        bigint id PK
        bigint owner_user_id FK
        enum provider
        enum purpose
        enum visibility
        varchar storage_key
        varchar bucket
        varchar provider_resource_type
        varchar provider_delivery_type
        varchar provider_asset_id
        varchar url
        varchar original_filename
        varchar mime_type
        bigint size_bytes
        int width
        int height
        char checksum_sha256
        enum status
        datetime upload_expires_at
        datetime verified_at
        datetime created_at
        datetime updated_at
        datetime deleted_at
    }
    users |o--o{ activity_logs : "actor_user_id"
    media_assets |o--o{ categories : "image_asset_id"
    media_assets |o--o{ food_images : "asset_id"
    media_assets |o--o{ foods : "image_asset_id"
    users |o--o{ media_assets : "owner_user_id"
    users ||--o{ notifications : "user_id"
    orders ||--o{ realtime_events : "order_id"
    media_assets |o--o{ restaurant_documents : "asset_id"
    media_assets |o--o{ restaurants : "cover_asset_id"
    media_assets |o--o{ restaurants : "logo_asset_id"
    media_assets |o--o{ shipper_documents : "asset_id"
    media_assets |o--o{ users : "avatar_asset_id"
```

*Bảng ngoài nhóm xuất hiện trong sơ đồ (chỉ để thể hiện quan hệ, không liệt kê cột): `categories`, `food_images`, `foods`, `orders`, `restaurant_documents`, `restaurants`, `shipper_documents`, `users`.*
