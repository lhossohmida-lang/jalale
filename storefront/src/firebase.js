import { initializeApp } from 'firebase/app';
import {
  collection,
  doc,
  getFirestore,
  onSnapshot,
  runTransaction,
  setDoc,
} from 'firebase/firestore';

// معرّف المحل متغيّر بيئة — الموقع نفسه يخدم أي محل بلا تعديل كود.
export const STORE_ID = import.meta.env.VITE_STORE_ID;

const app = initializeApp({
  apiKey: import.meta.env.VITE_FB_API_KEY,
  projectId: import.meta.env.VITE_FB_PROJECT_ID,
  appId: import.meta.env.VITE_FB_APP_ID,
  messagingSenderId: import.meta.env.VITE_FB_SENDER_ID,
});

export const db = getFirestore(app);

/// المنتجات المنشورة — **قراءة بلا مصادقة** من المرآة العامة.
///
/// لا `where` مع `orderBy`: الفلترة والفرز في المتصفّح. السبب نفسه الذي في
/// التطبيق — كل تركيب منهما يطلب فهرساً مركّباً، وأوّل حدوثه يُظهر للزائر
/// صفحة فارغة بلا تفسير.
export function watchProducts(callback) {
  const ref = collection(db, 'publicCatalog', STORE_ID, 'products');
  return onSnapshot(ref, (snap) => {
    const items = snap.docs
      .map((d) => ({ id: d.id, ...d.data() }))
      .filter((p) => p.publishedToStore);
    callback(items);
  });
}

/// أقسام المحل — بطاقاتها هي أول ما يراه الزائر.
///
/// تُقرأ باشتراك مثل الهوية: إضافة قسم أو تغيير صورته من التطبيق يظهر في
/// الموقع **بلا إعادة نشر**.
export function watchDepartments(callback) {
  const ref = doc(db, 'publicCatalog', STORE_ID, 'meta', 'departments');
  return onSnapshot(ref, (snap) => {
    const data = snap.data();
    callback(Array.isArray(data?.departments) ? data.departments : []);
  });
}

/// هوية المتجر **حيّة**: الاسم والجملة والهاتف والروابط تتغيّر من التطبيق
/// بلا إعادة نشر الموقع. لهذا تُقرأ باشتراك لا بقيمة مبنيّة وقت البناء.
export function watchStorefront(callback) {
  const ref = doc(db, 'publicCatalog', STORE_ID, 'meta', 'storefront');
  return onSnapshot(ref, (snap) => callback(snap.data() || {}));
}

/// يحجز رقم طلب متسلسلاً ثم يكتب الطلب.
///
/// 🔒 العدّاد يُزاد **بواحد فقط** — تفرضه قواعد الأمان
/// (`value <= resource.value + 1`). بلا ذلك يستطيع أي زائر أن يقفز به إلى
/// مليون فتصير أرقام الطلبات بلا معنى.
export async function submitOrder(order) {
  const counterRef = doc(db, 'publicOrders', STORE_ID, 'meta', 'counter');

  const number = await runTransaction(db, async (tx) => {
    const snap = await tx.get(counterRef);
    const next = (snap.exists() ? snap.data().value : 0) + 1;
    tx.set(counterRef, { value: next });
    return next;
  });

  const orderRef = doc(collection(db, 'publicOrders', STORE_ID, 'orders'));
  await setDoc(orderRef, {
    ...order,
    number,
    // الطلبات **كاش/COD دائماً**: التقسيط حضوري في المحل فقط لأنه يقتضي
    // معرفة الزبون وتوقيعه على جدول.
    payment: 'cod',
    status: 'new',
    createdAt: new Date().toISOString(),
  });

  return number;
}
