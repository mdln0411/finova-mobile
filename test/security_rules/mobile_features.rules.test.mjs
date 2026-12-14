import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, updateDoc, collection,
  serverTimestamp, Timestamp, writeBatch } from 'firebase/firestore';

// Project demo khusus lokal; tidak pernah memakai finova-8592e.
// Cakupan: cost center dan foto bukti transaksi.
let env;
const projectId = 'demo-finova-onboarding';
const companyId = 'manager';
const db = (uid) => env.authenticatedContext(uid,
  { email: `${uid}@example.com`, email_verified: true }).firestore();
const txRef = (store, id = 'tx1') => doc(store, 'companies', companyId, 'transactions', id);
const receiptRef = (store, id = 'tx1') =>
  doc(store, 'companies', companyId, 'transaction_receipts', id);
const ccRef = (store, id = 'cc1') => doc(store, 'companies', companyId, 'cost_centers', id);
const today = () => Timestamp.fromDate(new Date(new Date().toISOString().slice(0, 10) + 'T00:00:00Z'));

function tx(createdBy, changes = {}) {
  return { type: 'expense', amount: 150000, date: today(), description: 'Beli ATK',
    cashAccountId: '1100', categoryAccountId: '5900', status: 'pending', createdBy,
    createdAt: serverTimestamp(), approvedBy: null, approvedAt: null, rejectReason: null,
    costCenterId: null, hasReceipt: false, ...changes };
}
const receipt = (createdBy, changes = {}) => ({ image: '/9j/4AAQSkZJRg==',
  contentType: 'image/jpeg', createdBy, createdAt: serverTimestamp(), ...changes });
const costCenter = (createdBy, changes = {}) => ({ name: 'Pemasaran', isActive: true,
  createdBy, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...changes });

const accounts = { '1000': ['asset', false], '1100': ['asset', true],
  '5000': ['expense', false], '5900': ['expense', true] };

async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const store = ctx.firestore();
    const now = Timestamp.now();
    for (const [uid, role] of [['manager', 'manager'], ['finance', 'finance'],
      ['finance2', 'finance']]) {
      await setDoc(doc(store, 'users', uid), { uid, displayName: 'Nama', email: `${uid}@example.com`,
        photoUrl: null, profileCompleted: true, createdAt: now, updatedAt: now });
      await setDoc(doc(store, 'company_access', uid), { uid, companyId, createdAt: now });
      await setDoc(doc(store, 'companies', companyId, 'members', uid),
        { uid, role, status: 'active', joinedAt: now });
    }
    await setDoc(doc(store, 'companies', companyId), { name: 'Finova', businessType: 'Jasa',
      bookkeepingStartDate: Timestamp.fromDate(new Date('2026-01-01T00:00:00Z')), address: '',
      phoneNumber: '', email: '', logoSvg: null, currency: 'IDR', createdBy: companyId,
      status: 'active', createdAt: now, updatedAt: now });
    for (const [code, [type, isPosting]] of Object.entries(accounts)) {
      await setDoc(doc(store, 'companies', companyId, 'chart_of_accounts', code), { code,
        name: `Akun ${code}`, type, normalBalance: 'debit',
        parentCode: isPosting ? `${code[0]}000` : null, isPosting, isActive: true,
        createdBy: 'manager', createdAt: now, updatedAt: now });
    }
    for (const [id, isActive] of [['aktif', true], ['nonaktif', false]]) {
      await setDoc(ccRef(store, id), { name: `CC ${id}`, isActive, createdBy: 'manager',
        createdAt: now, updatedAt: now });
    }
  });
}

before(async () => {
  env = await initializeTestEnvironment({ projectId, firestore: {
    host: '127.0.0.1', port: 8085,
    rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
  } });
});
beforeEach(async () => { await env.clearFirestore(); await seed(); });
after(async () => env?.cleanup());

test('CC: Manager membuat/menonaktifkan, Finance hanya membaca, tidak bisa dihapus', async () => {
  await assertSucceeds(setDoc(ccRef(db('manager'), 'baru'), costCenter('manager')));
  await assertFails(setDoc(ccRef(db('finance'), 'f'), costCenter('finance')));
  await assertSucceeds(getDocs(collection(db('finance'), 'companies', companyId, 'cost_centers')));
  await assertSucceeds(updateDoc(ccRef(db('manager'), 'aktif'),
    { isActive: false, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ccRef(db('finance'), 'aktif'),
    { isActive: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(ccRef(db('manager'), 'nonaktif'),
    { name: 'Ganti nama', updatedAt: serverTimestamp() }));
  for (const changes of [{ name: 'A' }, { name: 'a'.repeat(61) }, { name: ' Spasi' },
    { name: 'Baris\nbaru' }, { isActive: false }, { extra: 1 }]) {
    await assertFails(setDoc(ccRef(db('manager'), 'bad'), costCenter('manager', changes)));
  }
});

test('TX: cost center harus ada dan aktif; transaksi tanpa field baru tetap sah', async () => {
  const store = db('finance');
  await assertSucceeds(setDoc(txRef(store, 'a'), tx('finance', { costCenterId: 'aktif' })));
  await assertFails(setDoc(txRef(store, 'b'), tx('finance', { costCenterId: 'nonaktif' })));
  await assertFails(setDoc(txRef(store, 'c'), tx('finance', { costCenterId: 'hilang' })));
  await assertFails(setDoc(txRef(store, 'd'), tx('finance', { hasReceipt: 'ya' })));
  const { costCenterId, hasReceipt, ...legacy } = tx('finance');
  await assertSucceeds(setDoc(txRef(store, 'e'), legacy));
  // Pembuat dapat mengganti cost center selama pending.
  await assertSucceeds(updateDoc(txRef(store, 'a'), { costCenterId: null }));
});

test('TX: pihak transaksi opsional, string 1-100 karakter, bisa diubah pembuat', async () => {
  const store = db('finance');
  await assertSucceeds(setDoc(txRef(store, 'p1'),
    tx('finance', { counterparty: 'Indomaret Pintu Tiga USU' })));
  await assertSucceeds(setDoc(txRef(store, 'p2'), tx('finance', { counterparty: null })));
  await assertSucceeds(setDoc(txRef(store, 'p3'), tx('finance', { counterparty: 'a'.repeat(100) })));
  await assertFails(setDoc(txRef(store, 'p4'), tx('finance', { counterparty: '' })));
  await assertFails(setDoc(txRef(store, 'p5'), tx('finance', { counterparty: 'a'.repeat(101) })));
  await assertFails(setDoc(txRef(store, 'p6'), tx('finance', { counterparty: 123 })));
  // Pembuat dapat mengganti atau mengosongkan selama pending.
  await assertSucceeds(updateDoc(txRef(store, 'p1'), { counterparty: 'PT Maju Bersama' }));
  await assertSucceeds(updateDoc(txRef(store, 'p1'), { counterparty: null }));
});

test('Bukti: ditulis atomik bersama transaksi oleh pembuatnya', async () => {
  const store = db('finance');
  const batch = writeBatch(store);
  batch.set(txRef(store), tx('finance', { hasReceipt: true }));
  batch.set(receiptRef(store), receipt('finance'));
  await assertSucceeds(batch.commit());
  await assertSucceeds(getDoc(receiptRef(db('manager'))));
  await assertFails(getDocs(collection(db('manager'), 'companies', companyId,
    'transaction_receipts')));
  // Ganti foto (set pada dokumen yang ada) tetap diizinkan.
  await assertSucceeds(setDoc(receiptRef(store), receipt('finance',
    { contentType: 'image/png' })));
});

test('Bukti: ditolak bila format/ukuran salah, bukan pembuat, atau transaksi tidak pending', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const s = ctx.firestore();
    await setDoc(txRef(s, 'mine'), { ...tx('finance', { hasReceipt: true }), createdAt: Timestamp.now() });
    await setDoc(txRef(s, 'flagless'), { ...tx('finance'), createdAt: Timestamp.now() });
    await setDoc(txRef(s, 'done'), { ...tx('finance', { hasReceipt: true, status: 'approved',
      approvedBy: 'manager', approvedAt: Timestamp.now() }), createdAt: Timestamp.now() });
  });
  for (const changes of [{ contentType: 'application/pdf' }, { image: '' },
    { image: 'a'.repeat(900001) }, { createdBy: 'manager' }, { extra: true }]) {
    await assertFails(setDoc(receiptRef(db('finance'), 'mine'), receipt('finance', changes)));
  }
  await assertFails(setDoc(receiptRef(db('finance2'), 'mine'), receipt('finance2')));
  await assertFails(setDoc(receiptRef(db('finance'), 'flagless'), receipt('finance')));
  await assertFails(setDoc(receiptRef(db('finance'), 'done'), receipt('finance')));
  await assertSucceeds(setDoc(receiptRef(db('finance'), 'mine'), receipt('finance')));
});

test('Bukti: dihapus bersama transaksi atau saat flag dimatikan; tidak oleh orang lain', async () => {
  const store = db('finance');
  for (const id of ['t1', 't2']) {
    const batch = writeBatch(store);
    batch.set(txRef(store, id), tx('finance', { hasReceipt: true }));
    batch.set(receiptRef(store, id), receipt('finance'));
    await assertSucceeds(batch.commit());
  }
  // Orang lain tidak dapat menghapus.
  const intruder = db('finance2');
  const other = writeBatch(intruder);
  other.delete(receiptRef(intruder, 't1'));
  await assertFails(other.commit());
  // Hapus foto saat edit: flag hasReceipt ikut dimatikan.
  const edit = writeBatch(store);
  edit.update(txRef(store, 't1'), { hasReceipt: false });
  edit.delete(receiptRef(store, 't1'));
  await assertSucceeds(edit.commit());
  // Hapus transaksi beserta fotonya.
  const remove = writeBatch(store);
  remove.delete(txRef(store, 't2'));
  remove.delete(receiptRef(store, 't2'));
  await assertSucceeds(remove.commit());
});
