---
trigger: model_decision
description: Minta pendapat kedua dari Claude Code (CLI `claude`) saat owner minta diskusi/second opinion, saat ragu soal desain, akuntansi, atau sebelum perubahan besar.
---

# Diskusi dengan Claude Code

Claude Code terpasang di PC ini (perintah `claude`) dan mengenal proyek ini lewat `docs/HANDOFF.md` dan `~/.claude/CLAUDE.md`. Kamu (agy) bisa bertanya ke Claude lewat terminal; Claude tidak bisa memanggil kamu.

## Kapan dipakai
- Owner bilang "diskusi sama Claude", "tanya Claude", "minta pendapat kedua".
- Keputusan besar: arah UI, aturan jurnal/akuntansi, skema DB/Firestore, rules keamanan.
- Kamu ragu antara dua solusi, atau ingin review rencana/diff sebelum dikerjakan.
Jangan dipakai untuk tugas kecil yang jelas: tiap panggilan memakai kuota Claude owner.

## Cara memanggil
Jalankan dari root proyek, mode baca saja supaya Claude tidak mengedit file yang sedang kamu kerjakan:

```
claude -p "<pertanyaan lengkap + konteks>" --allowedTools "Read,Grep,Glob"
```

- Sertakan konteks di pertanyaan: tujuan, file terkait, pilihan yang sedang ditimbang, dan apa yang kamu mau (kritik, pilih salah satu, cari bug).
- Untuk review diff: minta Claude menjalankan sendiri dengan menambah `Bash(git diff:*)` ke `--allowedTools`, contoh `--allowedTools "Read,Grep,Glob,Bash(git diff:*)"`.
- Lanjutkan diskusi yang sama: tambah `--continue` pada panggilan berikutnya.
- Batas waktu: kalau tidak menjawab dalam ~3 menit, hentikan dan lanjut sendiri.

## Setelah dapat jawaban
- Timbang, jangan telan mentah. Kalau tidak setuju, tanya balik dengan alasan (pakai `--continue`).
- Laporkan ke owner singkat: pendapat Claude, pendapatmu, keputusan yang diambil.
- Keputusan yang mengikat dicatat di `docs/HANDOFF.md` supaya kedua agent tahu.

## Pembagian kerja
- Hanya satu agent yang mengedit kode dalam satu waktu. Yang lain cukup membaca/mereview.
- Desain di Google Stitch (MCP `stitch` ada di agy) bisa kamu buat, lalu minta Claude mengkritik dengan skill `web-design-guidelines` / `ui-ux-pro-max`.
