# DeptClaim — ระบบเบิกเงินค่าวัสดุของแผนก (Full-Stack)

หน้าเว็บใน `public/` และแอป Flutter ใช้ Node.js API ชุดเดียวกัน โดยข้อมูลบัญชี วัสดุ และคำขอจัดเก็บใน MySQL `DeptClaim`

## ตั้งค่า backend และ MySQL

1. เปิด Laragon และเริ่ม MySQL
2. ถ้าเป็นฐานข้อมูลใหม่ ให้นำเข้า `database/DeptClaim.sql` ผ่าน phpMyAdmin
3. ถ้ามีฐานข้อมูลเดิม ให้สำรองข้อมูลก่อน แล้วนำเข้า `database/migrations/20261218_backend_integration.sql` **ครั้งเดียว** แทนการนำเข้า `DeptClaim.sql` ซ้ำ เพราะไฟล์หลักมีคำสั่งลบและสร้างตารางใหม่
4. สร้างไฟล์ `.env` จากค่าของเครื่องตัวเอง:

   ```env
   DATABASE_URL="mysql://USER:PASSWORD@127.0.0.1:3306/DeptClaim"
   JWT_SECRET="ใส่ค่าแบบสุ่มที่คาดเดายาก"
   PORT=3000
   SUPABASE_URL="https://YOUR_PROJECT.supabase.co"
   SUPABASE_SERVICE_ROLE_KEY="เก็บไว้เฉพาะ backend ห้ามใส่ใน Flutter"
   SUPABASE_AVATAR_BUCKET="profile-photos"
   ```

5. หยุด backend instance เดิมก่อน หากกำลังรันอยู่ จากนั้นติดตั้งและเริ่ม API:
   ```cmd
   cd /d C:\laragon\www\DeptClaim-backend
   npm install
   npx prisma generate
   npm start
   ```

เปิดหน้าเว็บ backend ได้ที่ `http://localhost:3000` โดยหน้าเว็บเรียก API แบบ same-origin ที่ `/api`

สร้าง bucket ชื่อ `profile-photos` (หรือค่าที่ตั้งใน `SUPABASE_AVATAR_BUCKET`) ใน Supabase Storage และตั้ง bucket ให้ public เพื่อให้ URL รูปโปรไฟล์ที่เก็บใน MySQL เปิดแสดงได้ รูปใหม่จะถูกอัปโหลดไป Supabase Storage ส่วน MySQL จะเก็บ URL เท่านั้น หากยังไม่กำหนด Supabase การใช้งาน API และคำขอเบิกยังทำงานด้วย MySQL ได้ แต่การอัปโหลดรูปโปรไฟล์จะตอบกลับว่า Storage ยังไม่ได้ตั้งค่า

Backend จะส่ง Supabase Realtime broadcast ชื่อ `refresh` บน channel `deptclaim:refresh` หลังมีการสร้าง/แก้ไข/ลบคำขอหรือการแจ้งเตือน โดย payload ว่าง ไม่มีข้อมูลส่วนบุคคล Flutter จะใช้สัญญาณนี้เพื่อโหลดข้อมูลล่าสุดจาก API/MySQL; การ polling ทุก 15 วินาทียังคงเป็น fallback

หมวดวัสดุใช้คอลัมน์ `materials.category` ซึ่งเป็นข้อความ ไม่ต้องเพิ่ม enum หรือแก้ชนิดคอลัมน์เพื่อเพิ่มหมวดใหม่ ไฟล์ฐานข้อมูลและ migration นี้เพิ่มวัสดุตัวอย่างในหมวด `อื่นๆ` ไว้ให้แล้ว หากต้องการเพิ่มวัสดุอื่น ให้เพิ่มข้อมูลใน `materials` เช่น:

```sql
INSERT INTO `materials` (`sku`, `name`, `category`, `unit`, `std_price`, `active`)
VALUES ('MAT-OTHER-002', 'หัวแปลง USB-C', 'อื่นๆ', 'ชิ้น', 85.00, 1);
```

รายการในหน้าเว็บและ Flutter จะโหลดจาก `GET /api/materials`; ราคาวัสดุมาตรฐานจะยืนยันจาก backend ส่วนรายการที่ระบุเองในหมวด `อื่นๆ` จะเก็บชื่อ หมวด หน่วย และราคาที่กรอกลง `request_items`

## เชื่อมแอป Flutter

รัน backend ก่อน แล้วเปิด Flutter:

```cmd
cd /d C:\DeptClaim-frontend
flutter pub get
flutter run -d chrome --dart-define=DEPTCLAIM_API_URL=http://localhost:3000/api --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLIC_KEY
```

ถ้ารันบน Android Emulator ให้ใช้ `http://10.0.2.2:3000/api` แทน `localhost`; ถ้าใช้โทรศัพท์จริง ให้ใช้ IP ของเครื่องที่รัน backend และอนุญาตการเชื่อมต่อผ่าน firewall

`SUPABASE_PUBLISHABLE_KEY` เป็น public/publishable key สำหรับ Realtime ในแอปเท่านั้น ห้ามนำ `SUPABASE_SERVICE_ROLE_KEY` ไปไว้ใน Flutter, หน้าเว็บ หรือ repository; key ดังกล่าวใช้เฉพาะใน `.env` ของ backend และไม่ใช้ Supabase Auth เป็นแหล่งบัญชีผู้ใช้

บัญชีตัวอย่างหลังนำเข้า `DeptClaim.sql` ใช้ชื่อผู้ใช้ `staff`, `approver`, `finance`, `admin` หรืออีเมลของบัญชี และรหัสผ่าน `password123` การสมัครจาก Flutter จะสร้างบัญชี role `staff` เท่านั้น; ผู้ดูแลสามารถกำหนด role ผ่านระบบ backend

ถ้าใช้ฐานข้อมูลเดิม migration จะไม่เปลี่ยนรหัสผ่านของบัญชีเดิม ให้ใช้รหัสผ่านที่ตั้งไว้ก่อนหน้า
