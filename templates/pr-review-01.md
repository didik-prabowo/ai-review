<!-- Template: review PR komprehensif (multi-agent) — ~/.claude/templates/pr-review-01.md -->
<!-- Bukan untuk review cepat/harian. Isi komentar bahasa Indonesia; header English. -->

## Verdict: <✅ Siap merge | 🟡 Siap merge setelah <X> | 🟡 Butuh perbaikan: <ringkas> | ❌ Jangan merge>

<satu kalimat alasannya>.

### 📋 Context

<2–3 kalimat: apa yang diubah PR ini, apa yang direview, dan cakupannya.>

### ✅ Verified

<!-- Satu bullet = satu klaim yang dicek langsung ke kode. Sanity maupun tiap
     dimensi (correctness, security, architecture, readability, performance)
     boleh masing-masing lebih dari satu bullet; dimensinya terbaca sendiri
     dari isinya. -->
- <Sanity: build lulus, tes lulus, config lengkap, tidak ada secret ter-commit>
- <...klaim yang terverifikasi...>

### 🔍 Findings

<!-- Urut by leverage; yang dikonfirmasi ≥2 reviewer disebut duluan; maks ~5 butir.
     Satu temuan = satu calon perbaikan konkret + file:line. -->
1. **🔴 Blocker** — <harus berubah sebelum merge; wajib saran fix>
2. **🟠 Major** — <harus diperbaiki, boleh lewat follow-up>
3. **🔵 Minor** — <nit; kalau cuma ini, pertimbangkan tak perlu disebut>

### 💡 Suggestions

- <nice-to-have, plain bullet>  <!-- kalau tak ada: hapus section ini beserta headernya -->

### 🚧 Not reviewed

<batasan review: dimensi n/a, klaim yang tidak diulang independen, file biner yang
hanya disample, komponen lain di luar PR (mis. sisi consumer)>

<!-- ==================== ATURAN (tidak ikut terpost) ====================
- Header `## Verdict:` langsung diikuti icon + verdict bold di baris yang sama;
  alasannya satu kalimat di baris berikutnya. Perubahan yang memperbaiki kesehatan
  kode tetap layak approve walau tak sempurna; pelanggaran aturan = Finding,
  bukan opinion.
- Kelima dimensi (correctness, security, architecture, readability, performance)
  semuanya dilewati tiap review — muncul sebagai bullet Verified (boleh >1 bullet
  per dimensi), Finding, atau Not reviewed. Tidak ada label/pola wajib.
- Sanity check yang gagal bukan bullet Verified — pindah ke Findings.
- Spec silence is not permission: perilaku baru yang tidak ada di Jira/spec
  ditandai, bukan dianggap disengaja.
- Klaim Verified dicek ke kode aslinya (bukan dari diff saja); temuan diuji dulu
  (mental mutation: balik kondisinya — benarkah tidak terdeteksi?).
- PR kecil: Context + Verified cukup 2–3 kalimat/butir; section tetap ada.
- Section yang tidak punya isi dihapus beserta headernya; jangan menulis header kosong
  atau "tidak ada" hanya untuk mengisi (Suggestions paling sering kosong).
- Icon konsisten: header 📋 Context · ✅ Verified · 🔍 Findings · 💡 Suggestions ·
  🚧 Not reviewed; severity 🔴 Blocker / 🟠 Major / 🔵 Minor; verdict ✅/🟡/❌.
  Icon hanya di header dan severity, tidak di badan teks.
- Teks yang diposting hanya hasil: apa yang dicek, temuannya, sarannya. Jangan
  menyebut nama skill, nama agen/subagent, nama tool, "pass" atau "ronde" review,
  jumlah agen, berapa lama, atau berapa kali sesuatu dijalankan. Penulis dan
  reviewer manusia tidak perlu tahu cara review ini dikerjakan.
- Klaim ditulis dengan buktinya (file:line, perintah, atau hasilnya), bukan siapa
  atau apa yang menemukannya. "Kondisi dibalik, test tetap hijau" boleh;
  "agen mutation-testing menemukan…" tidak.
- Yang belum terverifikasi tetap ditandai di baris klaimnya atau di Not reviewed
  ("belum direproduksi"), tanpa menyebut alat yang tidak sempat jalan.
- Post hanya setelah penulis review setuju:
  gh pr review <n> --approve|--request-changes --body-file <file>
  (Siap merge → approve; Butuh perbaikan/Jangan merge → request-changes.)
-->
