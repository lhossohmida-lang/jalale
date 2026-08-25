import { useEffect, useMemo, useState } from 'react';
import {
  STORE_ID,
  submitOrder,
  watchDepartments,
  watchProducts,
  watchStorefront,
} from './firebase';
import { WILAYAS } from './wilayas';

const money = (v) => new Intl.NumberFormat('en').format(Math.round(v * 100) / 100);

/// رموز QR للتذييل — تُبنى من خدمة صور خارجية بلا مكتبة.
const qr = (data, size = 120) =>
  `https://api.qrserver.com/v1/create-qr-code/?size=${size}x${size}&data=${encodeURIComponent(data)}`;

export default function App() {
  const [products, setProducts] = useState([]);
  const [departments, setDepartments] = useState([]);
  const [store, setStore] = useState({});
  const [cart, setCart] = useState([]);
  const [type, setType] = useState('');
  const [query, setQuery] = useState('');
  const [checkout, setCheckout] = useState(false);

  // القسم المفتوح. null = شاشة بطاقات الأقسام، وهي أول ما يراه الزائر.
  const [department, setDepartment] = useState(null);

  useEffect(() => watchProducts(setProducts), []);
  useEffect(() => watchDepartments(setDepartments), []);
  useEffect(() => watchStorefront(setStore), []);

  // أصناف القسم المفتوح وحده — لا أصناف المحل كلّها. عرضُ «ثلاجات» لمن فتح
  // قسم الهواتف يجعل الفلاتر ضوضاء بدل أن تكون اختصاراً.
  const types = useMemo(() => {
    if (!department) return [];
    const inDept = products.filter((p) => p.department === department.id);
    return [...new Set(inDept.map((p) => p.type).filter(Boolean))];
  }, [products, department]);

  const visible = useMemo(() => {
    const q = query.trim().toLowerCase();
    return products.filter((p) => {
      if (department && p.department !== department.id) return false;
      if (type && p.type !== type) return false;
      if (!q) return true;
      return (p.name || '').toLowerCase().includes(q);
    });
  }, [products, department, type, query]);

  // بلا أقسام منشورة يُعرض كل شيء مباشرةً: متجرٌ صغير لا يُجبر على إنشاء
  // أقسام قبل أن يعرض أول منتج.
  const showDepartmentCards = departments.length > 0 && !department;

  const add = (product) => {
    setCart((c) => {
      const i = c.findIndex((l) => l.id === product.id);
      if (i >= 0) {
        const next = [...c];
        next[i] = { ...next[i], quantity: next[i].quantity + 1 };
        return next;
      }
      return [...c, { ...product, quantity: 1 }];
    });
  };

  const total = cart.reduce((s, l) => s + l.salePrice * l.quantity, 0);

  if (!STORE_ID || STORE_ID === 'REPLACE_ME') {
    return (
      <div dir="rtl" className="min-h-screen grid place-items-center p-8 font-arabic">
        <p className="text-ink-soft text-center">
          المتجر غير مهيّأ: اضبط <code>VITE_STORE_ID</code> في متغيّرات البيئة.
        </p>
      </div>
    );
  }

  return (
    <div
      dir="rtl"
      className="min-h-screen font-arabic text-ink"
      style={{
        background: 'linear-gradient(to bottom left, #FBDFD2, #D3E7F7)',
      }}
    >
      <header className="sticky top-0 z-10 backdrop-blur bg-sand-light/80 border-b border-sand-gold">
        <div className="max-w-6xl mx-auto px-4 py-3 flex items-center gap-3">
          <div className="flex-1">
            <h1 className="text-xl font-extrabold">{store.storeName || 'المتجر'}</h1>
            {store.tagline && (
              <p className="text-xs text-ink-soft">{store.tagline}</p>
            )}
          </div>
          {store.phone && (
            <a
              href={`tel:${store.phone}`}
              className="text-sm px-3 py-1.5 rounded-xl border border-sand-accent/40"
            >
              {store.phone}
            </a>
          )}
          <button
            onClick={() => setCheckout(true)}
            disabled={cart.length === 0}
            className="px-4 py-2 rounded-xl bg-sand-accent text-white font-bold disabled:opacity-40"
          >
            السلة ({cart.reduce((s, l) => s + l.quantity, 0)})
          </button>
        </div>
      </header>

      <main className="max-w-6xl mx-auto px-4 py-5">
        {showDepartmentCards ? (
          <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
            {departments.map((d) => {
              const count = products.filter((p) => p.department === d.id).length;
              return (
                <button
                  key={d.id}
                  onClick={() => {
                    setDepartment(d);
                    setType('');
                  }}
                  className="rounded-2xl bg-white/60 border border-sand-gold p-3 hover:shadow-lg transition"
                >
                  <div className="aspect-square rounded-xl overflow-hidden bg-sand-gold/40 mb-2 grid place-items-center">
                    {d.imageUrl ? (
                      <img
                        src={d.imageUrl}
                        alt={d.name}
                        loading="lazy"
                        className="w-full h-full object-cover"
                      />
                    ) : (
                      <span className="text-4xl text-ink-soft">▦</span>
                    )}
                  </div>
                  <h2 className="font-extrabold text-sm text-center">{d.name}</h2>
                  <p className="text-xs text-ink-soft text-center">{count} منتج</p>
                </button>
              );
            })}
          </div>
        ) : (
          <>
            {department && (
              <button
                onClick={() => {
                  setDepartment(null);
                  setType('');
                  setQuery('');
                }}
                className="mb-3 text-sm font-bold text-sand-accent"
              >
                ← كل الأقسام
              </button>
            )}

            <div className="flex flex-wrap gap-2 mb-4">
              <input
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder="بحث"
                className="flex-1 min-w-48 px-4 py-2 rounded-xl bg-white/60 border border-sand-gold outline-none"
              />
              {types.length > 0 && (
                <button
                  onClick={() => setType('')}
                  className={
                    type === ''
                      ? 'px-3 py-2 rounded-xl bg-sand-accent text-white'
                      : 'px-3 py-2 rounded-xl border border-sand-gold'
                  }
                >
                  الكل
                </button>
              )}
              {types.map((t) => (
                <button
                  key={t}
                  onClick={() => setType(t)}
                  className={
                    type === t
                      ? 'px-3 py-2 rounded-xl bg-sand-accent text-white'
                      : 'px-3 py-2 rounded-xl border border-sand-gold'
                  }
                >
                  {t}
                </button>
              ))}
            </div>

            {visible.length === 0 ? (
              <p className="text-center text-ink-soft py-20">لا توجد منتجات</p>
            ) : (
              <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                {visible.map((p) => (
                  <article
                    key={p.id}
                    className="rounded-2xl bg-white/60 border border-sand-gold p-3 flex flex-col"
                  >
                    <div className="aspect-square rounded-xl overflow-hidden bg-sand-gold/40 mb-2">
                      {p.images?.[0] && (
                        <img
                          src={p.images[0]}
                          alt={p.name}
                          loading="lazy"
                          className="w-full h-full object-cover"
                        />
                      )}
                    </div>
                    <h2 className="font-extrabold text-sm line-clamp-2 flex-1">
                      {p.name}
                    </h2>
                    {p.description && (
                      <p className="text-xs text-ink-soft line-clamp-2">
                        {p.description}
                      </p>
                    )}
                    <div className="flex items-center justify-between mt-2">
                      <span className="font-bold">{money(p.salePrice)} د.ج</span>
                      {/* الكمية لا تُنشر — منطقياً فقط: متوفّر أو لا. */}
                      {p.inStock ? (
                        <button
                          onClick={() => add(p)}
                          className="px-3 py-1.5 rounded-lg bg-sand-accent text-white text-sm font-bold"
                        >
                          أضف
                        </button>
                      ) : (
                        <span className="text-xs text-red-700 font-bold">نفد</span>
                      )}
                    </div>
                  </article>
                ))}
              </div>
            )}
          </>
        )}
      </main>

      <Footer store={store} />

      {checkout && (
        <Checkout
          cart={cart}
          total={total}
          onClose={() => setCheckout(false)}
          onDone={() => {
            setCart([]);
            setCheckout(false);
          }}
        />
      )}
    </div>
  );
}

function Footer({ store }) {
  const links = [
    store.facebookUrl && { label: 'Facebook', url: store.facebookUrl },
    store.instagramUrl && { label: 'Instagram', url: store.instagramUrl },
  ].filter(Boolean);

  if (links.length === 0) return null;

  return (
    <footer className="mt-10 border-t border-sand-gold bg-sand-light/70">
      <div className="max-w-6xl mx-auto px-4 py-6">
        <div className="flex flex-wrap gap-3 justify-center">
          {links.map((l) => (
            <a
              key={l.label}
              href={l.url}
              target="_blank"
              rel="noreferrer"
              className="px-4 py-2 rounded-xl border border-sand-accent/40 font-bold"
            >
              {l.label}
            </a>
          ))}
        </div>

        {/* رموز QR **مخفيّة على الهاتف**: لا أحد يمسح رمزاً معروضاً على
            الهاتف الذي يمسك به. تظهر على الشاشات الكبيرة وحدها. */}
        <div className="hidden md:flex gap-8 justify-center mt-6">
          {links.map((l) => (
            <div key={l.label} className="text-center">
              <img src={qr(l.url)} alt={l.label} className="w-24 h-24" />
              <p className="text-xs text-ink-soft mt-1">{l.label}</p>
            </div>
          ))}
        </div>
      </div>
    </footer>
  );
}

function Checkout({ cart, total, onClose, onDone }) {
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [wilaya, setWilaya] = useState('');
  const [address, setAddress] = useState('');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(null);
  const [error, setError] = useState('');

  const send = async () => {
    if (!name.trim() || !phone.trim() || !wilaya) {
      setError('الاسم والهاتف والولاية مطلوبة');
      return;
    }
    setBusy(true);
    setError('');
    try {
      const number = await submitOrder({
        customerName: name.trim(),
        phone: phone.trim(),
        wilaya,
        address: address.trim(),
        note: note.trim(),
        total,
        deliveryFee: 0,
        items: cart.map((l) => ({
          productId: l.id,
          name: l.name,
          quantity: l.quantity,
          unitPrice: l.salePrice,
          size: '',
          color: '',
        })),
      });
      setDone(number);
    } catch (e) {
      setError(String(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="fixed inset-0 bg-black/40 grid place-items-center p-4 z-20">
      <div className="bg-sand-light rounded-2xl w-full max-w-lg p-5 max-h-[90vh] overflow-auto">
        {done ? (
          <div className="text-center py-6">
            <p className="text-lg font-extrabold mb-2">تم إرسال طلبك</p>
            <p className="text-ink-soft">رقم الطلب: {done}</p>
            <p className="text-sm text-ink-soft mt-2">
              الدفع عند الاستلام. سنتّصل بك للتأكيد.
            </p>
            <button
              onClick={onDone}
              className="mt-5 px-5 py-2 rounded-xl bg-sand-accent text-white font-bold"
            >
              إغلاق
            </button>
          </div>
        ) : (
          <>
            <h2 className="text-lg font-extrabold mb-3">إتمام الطلب</h2>
            <ul className="mb-3 text-sm">
              {cart.map((l) => (
                <li key={l.id} className="flex justify-between py-1">
                  <span>
                    {l.name} × {l.quantity}
                  </span>
                  <span>{money(l.salePrice * l.quantity)}</span>
                </li>
              ))}
            </ul>
            <div className="flex justify-between font-extrabold border-t border-sand-gold pt-2 mb-4">
              <span>المجموع</span>
              <span>{money(total)} د.ج</span>
            </div>

            <div className="grid gap-2">
              <input
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="الاسم"
                className="px-3 py-2 rounded-xl bg-white/60 border border-sand-gold"
              />
              <input
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                placeholder="الهاتف"
                inputMode="tel"
                className="px-3 py-2 rounded-xl bg-white/60 border border-sand-gold"
              />
              <select
                value={wilaya}
                onChange={(e) => setWilaya(e.target.value)}
                className="px-3 py-2 rounded-xl bg-white/60 border border-sand-gold"
              >
                <option value="">اختر الولاية</option>
                {WILAYAS.map((w, i) => (
                  <option key={w} value={w}>
                    {i + 1} — {w}
                  </option>
                ))}
              </select>
              <input
                value={address}
                onChange={(e) => setAddress(e.target.value)}
                placeholder="العنوان"
                className="px-3 py-2 rounded-xl bg-white/60 border border-sand-gold"
              />
              <textarea
                value={note}
                onChange={(e) => setNote(e.target.value)}
                placeholder="ملاحظة"
                rows={2}
                className="px-3 py-2 rounded-xl bg-white/60 border border-sand-gold"
              />
            </div>

            {error && <p className="text-red-700 text-sm mt-2">{error}</p>}

            <div className="flex gap-2 mt-4">
              <button
                onClick={onClose}
                className="flex-1 px-4 py-2 rounded-xl border border-sand-accent/40 font-bold"
              >
                رجوع
              </button>
              <button
                onClick={send}
                disabled={busy}
                className="flex-1 px-4 py-2 rounded-xl bg-sand-accent text-white font-bold disabled:opacity-50"
              >
                {busy ? '…' : 'أرسل الطلب'}
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}
