# Bandingkan label artboard design/*.dc.html dengan teks layar build/tampilan/*.txt (jalankan test/tampilan_test.dart dulu).
# Pakai: python -I tool/banding_desain.py
import sys; sys.stdout.reconfigure(encoding="utf-8")
import re,html,os,sys
peta={'B-Dashboard':'dashboard_admin','B-DashboardOwner':'dashboard_owner','B-Lainnya':'lainnya','B-Notifikasi':'notifikasi','B-QuickAdd':'quick_add',
'C-Batal':'batal','C-BuatInvoice':'buat_invoice','C-CatatBayar':'catat_bayar','C-Invoices':'invoices','C-KirimWA':'kirim_wa','C-OrderDetail':'order_detail',
'C-Retur':'retur','C-SuratJalan':'surat_jalan_sheet','C-SuratJalanList':'surat_jalan','D-AlasanTelat':'alasan_telat','D-AturJam':'atur_jam',
'D-Produksi':'produksi','D-SelesaiTugas':'selesai_tugas','D-SisaSablon':'sisa_sablon','D-TugasDetail':'tugas_detail','D-TugasManual':'tugas_manual','D-Urgent':'urgent','D-Operator':'tugas_saya',
'E-Faktur':'faktur','E-MasterList':'master_list','E-POBaru':'po_baru','E-PODetail':'po_detail','E-ProdukDetail':'produk_detail','E-ProdukForm':'produk_form',
'E-Restock':'restock','E-Stok':'stok','E-StokOpname':'stok_opname','E-TerimaBarang':'terima_barang','F-BayarHutang':'bayar_hutang','F-Cashflow':'cashflow',
'F-CatatKas':'catat_kas','F-HutangPiutang':'hutang_piutang','F-ModalDividen':'modal','F-Piutang':'piutang','F-Rekonsiliasi':'rekonsiliasi','F-TagihanLain':'tagihan_lain',
'F-Transfer':'transfer','G-Ekspor':'ekspor','G-Jurnal':'jurnal','G-KunciPeriode':'kunci_periode','G-LabaPesanan':'laba_pesanan','G-LabaRugi':'laba_rugi',
'G-Laporan':'laporan_owner','G-LaporanProduksi':'laporan_produksi','G-LaporanStaf':'laporan_staf','G-Neraca':'neraca','H-CustomerBaru':'customer_form',
'H-CustomerDetail':'customer_detail','H-Customers':'customers','H-Prospek':'prospek','H-SupplierBaru':'supplier_form','H-SupplierDetail':'supplier_detail',
'H-Suppliers':'suppliers','I-AturanProduksi':'aturan_produksi','I-Backup':'backup','I-Error':'error_screen','I-Log':'log','I-Login':'login','I-NotifTema':'notif_tema',
'I-Onboarding':'onboarding','I-Pengaturan':'pengaturan','I-Persetujuan':'persetujuan','I-Profil':'profil_usaha','I-Rekening':'rekening','I-Staf':'staf'}
def label(f):
    s=open(f,encoding='utf-8').read()
    s=s[s.find('</helmet>'):s.find('<script type="text/x-dc"')]
    s=re.sub(r'<span class="ms[^"]*"[^>]*>.*?</span>','',s)
    s=re.sub(r'<div class="ghost".*?</div>','',s,flags=re.S)
    s=re.sub(r'\{\{.*?\}\}','',s)
    teks=[html.unescape(x).strip() for x in re.findall(r'>([^<>]+)<',s)]
    return [x for x in teks if re.search(r'[A-Za-z]{3}',x) and not re.search(r'\d',x) and 'Rp' not in x]
for art,png in sorted(peta.items()):
    f=f'design/{art}.dc.html'; t=f'build/tampilan/{png}.txt'
    if not os.path.exists(t): print(f'## {art}: (no render {png})'); continue
    layar=open(t,encoding='utf-8').read().lower()
    hilang=[x for x in dict.fromkeys(label(f)) if x.lower() not in layar]
    tot=len(set(label(f)))
    print(f'## {art} -> {png}: {tot-len(hilang)}/{tot} label ada; hilang: '+' | '.join(hilang[:25]))
