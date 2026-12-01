import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection,
  serverTimestamp, Timestamp } from 'firebase/firestore';

let env;
const projectId = 'demo-finova-onboarding';
const companyId = 'manager';
const db = (uid) => env.authenticatedContext(uid,
  { email: `${uid}@example.com`, email_verified: true }).firestore();
const anonymous = () => env.unauthenticatedContext().firestore();
const payableRef = (store, id = 'p1', company = companyId) =>
  doc(store, 'companies', company, 'payables', id);
const txRef = (store, id = 'tx1', company = companyId) =>
  doc(store, 'companies', company, 'transactions', id);
const day = (iso) => Timestamp.fromDate(new Date(`${iso}T00:00:00Z`));
const today = () => Timestamp.fromDate(
  new Date(`${new Date().toISOString().slice(0, 10)}T00:00:00Z`),
);

function payable(createdBy, changes = {}) {
  return {
    supplierName: 'Pemasok Finova',
    number: 'BILL-001',
    amount: 150000,
    expenseAccountId: '5900',
    issueDate: day('2026-02-01'),
    dueDate: day('2026-03-01'),
    description: 'Pembelian barang',
    status: 'pending',
    createdBy,
    createdAt: serverTimestamp(),
    approvedBy: null,
    approvedAt: null,
    rejectReason: null,
    ...changes,
  };
}

function tx(createdBy, changes = {}) {
  return {
    type: 'expense',
    amount: 50000,
    date: today(),
    description: 'Pembayaran utang',
    cashAccountId: '1100',
    categoryAccountId: '2100',
    payableId: 'approved',
    status: 'pending',
    createdBy,
    createdAt: serverTimestamp(),
    approvedBy: null,
    approvedAt: null,
    rejectReason: null,
    ...changes,
  };
}

const accounts = {
  '1000': ['asset', false],
  '1100': ['asset', true],
  '1200': ['asset', true],
  '2000': ['liability', false],
  '2100': ['liability', true],
  '4000': ['revenue', false],
  '4100': ['revenue', true],
  '5000': ['expense', false],
  '5300': ['expense', true],
  '5900': ['expense', true],
  '5800': ['expense', true, false],
};

async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const store = ctx.firestore();
    const now = Timestamp.now();
    for (const [uid, companyOf, role] of [
      ['manager', companyId, 'manager'],
      ['finance', companyId, 'finance'],
      ['finance2', companyId, 'finance'],
      ['other', 'other', 'manager'],
    ]) {
      await setDoc(doc(store, 'users', uid), {
        uid,
        displayName: 'Nama Pengguna',
        email: `${uid}@example.com`,
        photoUrl: null,
        profileCompleted: true,
        createdAt: now,
        updatedAt: now,
      });
      await setDoc(doc(store, 'company_access', uid), {
        uid,
        companyId: companyOf,
        createdAt: now,
      });
      await setDoc(doc(store, 'companies', companyOf, 'members', uid), {
        uid,
        role,
        status: 'active',
        joinedAt: now,
      });
    }
    for (const id of [companyId, 'other']) {
      await setDoc(doc(store, 'companies', id), {
        name: 'Finova',
        businessType: 'Jasa',
        bookkeepingStartDate: day('2026-01-01'),
        address: '',
        phoneNumber: '',
        email: '',
        logoSvg: null,
        currency: 'IDR',
        createdBy: id,
        status: 'active',
        createdAt: now,
        updatedAt: now,
      });
    }
    for (const [code, [type, isPosting, isActive = true]] of Object.entries(accounts)) {
      const group = `${code[0]}000`;
      await setDoc(doc(store, 'companies', companyId, 'chart_of_accounts', code), {
        code,
        name: `Akun ${code}`,
        type,
        normalBalance: ['asset', 'expense'].includes(type) ? 'debit' : 'credit',
        parentCode: isPosting ? group : null,
        isPosting,
        isActive,
        createdBy: 'manager',
        createdAt: now,
        updatedAt: now,
      });
    }
  });
}

async function seedPayable(id, data) {
  await env.withSecurityRulesDisabled(async (ctx) => setDoc(
    payableRef(ctx.firestore(), id),
    { ...data, createdAt: Timestamp.now() },
  ));
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {
      host: '127.0.0.1',
      port: 8085,
      rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await seed();
});
after(async () => env?.cleanup());

test('Payable: anggota aktif membuat utang pending dan validasi field', async () => {
  await assertSucceeds(setDoc(payableRef(db('finance'), 'f1'), payable('finance')));
  await assertSucceeds(setDoc(payableRef(db('manager'), 'm1'), payable('manager')));
  await assertSucceeds(getDoc(payableRef(db('manager'), 'f1')));
  await assertSucceeds(getDocs(collection(db('finance'), 'companies', companyId, 'payables')));
  for (const changes of [
    { status: 'approved' },
    { status: 'rejected' },
    { createdBy: 'manager' },
    { approvedBy: 'manager' },
    { approvedAt: serverTimestamp() },
    { amount: 0 },
    { amount: 1500.5 },
    { expenseAccountId: '5000' },
    { expenseAccountId: '4100' },
    { expenseAccountId: '5800' },
    { supplierName: ' ' },
    { number: '' },
    { dueDate: day('2025-12-31') },
    { dueDate: day('2026-01-31') },
    { issueDate: day('2025-12-31') },
    { issueDate: day('2099-01-01'), dueDate: day('2099-02-01') },
    { issueDate: null },
    { description: '' },
    { extra: true },
  ]) {
    await assertFails(setDoc(payableRef(db('finance'), 'invalid'), payable('finance', changes)));
  }
});

test('Payable: pembuat mengedit/menghapus miliknya hanya selama pending', async () => {
  await seedPayable('p1', payable('finance'));
  await seedPayable('p2', payable('finance'));
  await assertSucceeds(updateDoc(payableRef(db('finance'), 'p1'), {
    amount: 175000,
    supplierName: 'Pemasok Baru',
    issueDate: day('2026-02-15'),
  }));
  await assertFails(updateDoc(payableRef(db('finance'), 'p1'), {
    dueDate: day('2026-02-01'),
  }));
  await assertFails(updateDoc(payableRef(db('finance2'), 'p2'), { amount: 1 }));
  await assertFails(updateDoc(payableRef(db('manager'), 'p2'), { amount: 1 }));
  await assertFails(deleteDoc(payableRef(db('manager'), 'p2')));
  await assertFails(deleteDoc(payableRef(db('finance2'), 'p2')));
  await assertSucceeds(deleteDoc(payableRef(db('finance'), 'p2')));
  await assertFails(updateDoc(payableRef(db('finance'), 'p1'), {
    status: 'approved',
    amount: 100,
  }));
});

test('Payable: keputusan hanya oleh Manager dengan alasan penolakan', async () => {
  await seedPayable('approve', payable('finance'));
  await seedPayable('reject', payable('finance'));
  await assertFails(updateDoc(payableRef(db('finance'), 'approve'), {
    status: 'approved',
    approvedBy: 'finance',
    approvedAt: serverTimestamp(),
    rejectReason: null,
  }));
  await assertFails(updateDoc(payableRef(db('other'), 'approve'), {
    status: 'approved',
    approvedBy: 'other',
    approvedAt: serverTimestamp(),
    rejectReason: null,
  }));
  await assertFails(updateDoc(payableRef(db('manager'), 'approve'), {
    status: 'approved',
    approvedBy: 'finance',
    approvedAt: serverTimestamp(),
    rejectReason: null,
  }));
  await assertSucceeds(updateDoc(payableRef(db('manager'), 'approve'), {
    status: 'approved',
    approvedBy: 'manager',
    approvedAt: serverTimestamp(),
    rejectReason: null,
  }));
  await assertFails(updateDoc(payableRef(db('manager'), 'reject'), {
    status: 'rejected',
    approvedBy: 'manager',
    approvedAt: serverTimestamp(),
    rejectReason: 'x',
  }));
  await assertSucceeds(updateDoc(payableRef(db('manager'), 'reject'), {
    status: 'rejected',
    approvedBy: 'manager',
    approvedAt: serverTimestamp(),
    rejectReason: 'Nomor tagihan tidak cocok',
  }));
});

test('Payable: pembayaran harus tertaut ke payable approved dan akun Utang', async () => {
  await seedPayable('approved', payable('finance', {
    status: 'approved',
    approvedBy: 'manager',
    approvedAt: Timestamp.now(),
  }));
  await seedPayable('pending', payable('finance'));
  await assertSucceeds(setDoc(txRef(db('finance'), 'payment'), tx('finance')));
  await assertSucceeds(setDoc(txRef(db('finance'), 'regular-expense'), tx('finance', {
    categoryAccountId: '5900',
    payableId: null,
  })));
  for (const changes of [
    { payableId: 'pending' },
    { payableId: 'missing' },
    { type: 'income' },
    { categoryAccountId: '5900' },
    { categoryAccountId: '1300' },
    { receivableId: 'approved-receivable' },
  ]) {
    await assertFails(setDoc(txRef(db('finance'), 'invalid'), tx('finance', changes)));
  }
});

test('Payable: anonim, perusahaan lain, dan anggota nonaktif ditolak', async () => {
  await seedPayable('p1', payable('finance'));
  for (const store of [anonymous(), db('other')]) {
    await assertFails(getDoc(payableRef(store, 'p1')));
    await assertFails(getDocs(collection(store, 'companies', companyId, 'payables')));
    await assertFails(setDoc(payableRef(store, 'x'), payable('other')));
  }
  await env.withSecurityRulesDisabled(async (ctx) => updateDoc(
    doc(ctx.firestore(), 'companies', companyId, 'members', 'finance'),
    { status: 'inactive' },
  ));
  await assertFails(setDoc(payableRef(db('finance'), 'x'), payable('finance')));
});
