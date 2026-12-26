# Mâm — Supabase Keep-Alive Worker

Cloudflare Worker Cron chạy 3 ngày/lần (`0 2 */3 * *` UTC) để gọi RPC `public.keepalive_ping()` trên Supabase PostgreSQL, giữ dự án Free Tier không bị tự động pause sau 7 ngày.

- Không mở public HTTP endpoint (`fetch` trả `404`).
- Không cần `SUPABASE_ACCESS_TOKEN` (chỉ dùng `SUPABASE_URL` và `SUPABASE_ANON_KEY`).
- Không tự tắt sau 60 ngày không có commit như GitHub Actions.

## 1. Apply migration trên Supabase

Chạy `./scripts/deploy-supabase.sh` hoặc chạy trực tiếp nội dung file [20261226000006_keepalive_ping.sql](../../supabase/migrations/20261226000006_keepalive_ping.sql) trong **Supabase SQL Editor**.

Kiểm tra nhanh RPC:

```bash
curl -sS -i -X POST \
  -H "apikey: $SUPABASE_ANON_KEY" \
  -H "Authorization: Bearer $SUPABASE_ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{}' \
  "https://<PROJECT_REF>.supabase.co/rest/v1/rpc/keepalive_ping"
```

Kết quả mong đợi: `HTTP/2 200` trả về chuỗi timestamp hiện tại.

## 2. Deploy Worker lên Cloudflare (Free Tier)

```bash
cd workers/supabase-keepalive
npx wrangler login
npx wrangler secret put SUPABASE_URL       # https://<PROJECT_REF>.supabase.co
npx wrangler secret put SUPABASE_ANON_KEY  # anon/publishable key
npx wrangler deploy
```

## 3. Kiểm tra Cron Trigger

- Trong **Cloudflare Dashboard → Workers & Pages → `mam-supabase-keepalive` → Triggers → Cron Triggers**, bấm **Trigger** (hoặc kiểm tra **Logs** sau khi chạy) để xác nhận log `keepalive_ping OK (200)`.
- Hoặc test local với `npx wrangler dev --test-scheduled` rồi gọi `curl "http://localhost:8787/__scheduled"`.
