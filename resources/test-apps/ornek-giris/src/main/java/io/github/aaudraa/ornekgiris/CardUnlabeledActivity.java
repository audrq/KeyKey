package io.github.aaudraa.ornekgiris;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.os.Bundle;
import android.text.InputType;
import android.util.SparseArray;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewStructure;
import android.view.autofill.AutofillManager;
import android.view.autofill.AutofillValue;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/**
 * Adsız kart formu: Jetpack Compose ile yazılmış ve sisteme hiçbir ipucu,
 * kimlik ya da ad bildirmeyen bir kart ekleme ekranını Compose bağımlılığı
 * eklemeden `onProvideAutofillVirtualStructure` ile taklit eder.
 *
 * Kutuların etiketleri yalnızca ekrana çizilir, doldurma yapısına konmaz.
 * Yapıdaki sıra bilerek görsel sıra değildir (önce üç geniş kutu, ardından
 * sağdan sola CVV, Yıl, Ay). Ay ve Yıl dışarıdan doldurmayı reddeder.
 */
public class CardUnlabeledActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        ScrollView scroll = new ScrollView(this);
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(48, 240, 48, 48);

        TextView result = new TextView(this);
        UnlabeledCardView form = new UnlabeledCardView(this, result::setText);
        layout.addView(form);

        Button save = new Button(this);
        save.setText("Kartı kaydet");
        save.setOnClickListener(view -> {
            result.setText(form.summary());
            AutofillManager manager = getSystemService(AutofillManager.class);
            if (manager != null) manager.commit();
        });
        layout.addView(save);
        layout.addView(result);

        scroll.addView(layout);
        setContentView(scroll);
    }

    private interface SummaryListener {
        void onChanged(String summary);
    }

    /** Altı adsız sanal kutuyu çizen ve sisteme bildiren özel görünüm. */
    private static final class UnlabeledCardView extends View {
        private static final int ID_ALIAS = 1;
        private static final int ID_HOLDER = 2;
        private static final int ID_NUMBER = 3;
        private static final int ID_CVV = 4;
        private static final int ID_YEAR = 5;
        private static final int ID_MONTH = 6;

        private static final int INPUT_TYPE_CVV =
                InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD;

        private static final class VirtualBox {
            final int id;
            final String label;
            final String className;
            final int inputType;
            final boolean writable;
            final Rect rect = new Rect();
            String value = "";

            VirtualBox(int id, String label, String className, int inputType, boolean writable) {
                this.id = id;
                this.label = label;
                this.className = className;
                this.inputType = inputType;
                this.writable = writable;
            }
        }

        // Yapı sırası bilerek görsel sıra değil: ölçülen ekranla aynı.
        private final VirtualBox alias =
                new VirtualBox(ID_ALIAS, "Kart İsmi", "android.widget.EditText", 0, true);
        private final VirtualBox holder =
                new VirtualBox(ID_HOLDER, "Kart Üzerindeki İsim", "android.widget.EditText", 0, true);
        private final VirtualBox number =
                new VirtualBox(ID_NUMBER, "Kart Numarası", "android.widget.EditText", 0, true);
        private final VirtualBox cvv =
                new VirtualBox(ID_CVV, "CVV", "android.widget.EditText", INPUT_TYPE_CVV, true);
        private final VirtualBox year =
                new VirtualBox(ID_YEAR, "Yıl", null, 0, false);
        private final VirtualBox month =
                new VirtualBox(ID_MONTH, "Ay", null, 0, false);

        private final VirtualBox[] boxes = {alias, holder, number, cvv, year, month};

        private final SummaryListener listener;
        private final Paint borderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint focusedBorderPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint labelPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint valuePaint = new Paint(Paint.ANTI_ALIAS_FLAG);

        private int focusedId = -1;
        private int rejectedCount = 0;

        UnlabeledCardView(Context context, SummaryListener listener) {
            super(context);
            this.listener = listener;
            setImportantForAutofill(IMPORTANT_FOR_AUTOFILL_YES);
            setFocusable(true);
            setFocusableInTouchMode(true);

            float density = getResources().getDisplayMetrics().density;
            borderPaint.setStyle(Paint.Style.STROKE);
            borderPaint.setStrokeWidth(Math.max(2f, density));
            borderPaint.setColor(Color.GRAY);

            focusedBorderPaint.setStyle(Paint.Style.STROKE);
            focusedBorderPaint.setStrokeWidth(Math.max(4f, density * 2f));
            focusedBorderPaint.setColor(Color.rgb(242, 107, 29));

            labelPaint.setColor(Color.DKGRAY);
            labelPaint.setTextSize(12f * density);

            valuePaint.setColor(Color.BLACK);
            valuePaint.setTextSize(16f * density);
        }

        private int dp(int value) {
            return Math.round(value * getResources().getDisplayMetrics().density);
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int width = MeasureSpec.getSize(widthMeasureSpec);
            int pad = dp(8);
            int rowHeight = dp(56);
            int gap = dp(8);
            int desiredHeight = pad * 2 + rowHeight * 4 + gap * 3;
            setMeasuredDimension(width, resolveSize(desiredHeight, heightMeasureSpec));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            layoutBoxes(w);
        }

        private void layoutBoxes(int width) {
            int pad = dp(8);
            int rowHeight = dp(56);
            int gap = dp(8);
            int fullWidth = Math.max(0, width - pad * 2);
            int colWidth = Math.max(0, (fullWidth - gap * 2) / 3);

            int y0 = pad;
            int y1 = y0 + rowHeight + gap;
            int y2 = y1 + rowHeight + gap;
            int y3 = y2 + rowHeight + gap;

            alias.rect.set(pad, y0, pad + fullWidth, y0 + rowHeight);
            holder.rect.set(pad, y1, pad + fullWidth, y1 + rowHeight);
            number.rect.set(pad, y2, pad + fullWidth, y2 + rowHeight);

            month.rect.set(pad, y3, pad + colWidth, y3 + rowHeight);
            year.rect.set(pad + colWidth + gap, y3, pad + colWidth * 2 + gap, y3 + rowHeight);
            cvv.rect.set(pad + (colWidth + gap) * 2, y3, pad + fullWidth, y3 + rowHeight);
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int padX = dp(10);
            int labelOffsetY = dp(18);
            int valueOffsetY = dp(42);
            for (VirtualBox box : boxes) {
                Paint border = box.id == focusedId ? focusedBorderPaint : borderPaint;
                canvas.drawRect(box.rect, border);
                canvas.drawText(box.label, box.rect.left + padX, box.rect.top + labelOffsetY, labelPaint);
                if (!box.value.isEmpty()) {
                    canvas.drawText(box.value, box.rect.left + padX, box.rect.top + valueOffsetY, valuePaint);
                }
            }
        }

        // Öneri klavye şeridinde çıktığı için sistem klavyenin açılmasını bekler.
        @Override
        public boolean onCheckIsTextEditor() {
            return true;
        }

        @Override
        public InputConnection onCreateInputConnection(EditorInfo info) {
            info.inputType = InputType.TYPE_CLASS_NUMBER;
            return new BaseInputConnection(this, false);
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_UP) {
                int x = Math.round(event.getX());
                int y = Math.round(event.getY());
                for (VirtualBox box : boxes) {
                    if (box.rect.contains(x, y)) {
                        focusBox(box);
                        InputMethodManager keyboard =
                                getContext().getSystemService(InputMethodManager.class);
                        requestFocus();
                        keyboard.restartInput(this);
                        keyboard.showSoftInput(this, 0);
                        performClick();
                        return true;
                    }
                }
            }
            return super.onTouchEvent(event);
        }

        @Override
        public boolean performClick() {
            return super.performClick();
        }

        private void focusBox(VirtualBox box) {
            AutofillManager manager = getContext().getSystemService(AutofillManager.class);
            if (manager != null && focusedId != -1 && focusedId != box.id) {
                manager.notifyViewExited(this, focusedId);
            }
            focusedId = box.id;
            requestFocus();
            invalidate();
            if (manager != null) {
                int[] loc = new int[2];
                getLocationOnScreen(loc);
                Rect bounds = new Rect(
                        loc[0] + box.rect.left,
                        loc[1] + box.rect.top,
                        loc[0] + box.rect.right,
                        loc[1] + box.rect.bottom);
                manager.notifyViewEntered(this, box.id, bounds);
            }
        }

        @Override
        public void onProvideAutofillVirtualStructure(ViewStructure structure, int flags) {
            super.onProvideAutofillVirtualStructure(structure, flags);
            if (alias.rect.isEmpty() && getWidth() > 0) {
                layoutBoxes(getWidth());
            }
            structure.setChildCount(boxes.length);
            for (int i = 0; i < boxes.length; i++) {
                VirtualBox box = boxes[i];
                ViewStructure child = structure.newChild(i);
                child.setAutofillId(structure.getAutofillId(), box.id);
                child.setAutofillType(AUTOFILL_TYPE_TEXT);
                child.setVisibility(VISIBLE);
                child.setEnabled(true);
                child.setFocusable(true);
                child.setFocused(box.id == focusedId);
                child.setInputType(box.inputType);
                if (box.className != null) {
                    child.setClassName(box.className);
                }
                child.setDimens(
                        box.rect.left,
                        box.rect.top,
                        0,
                        0,
                        box.rect.width(),
                        box.rect.height());
                child.setAutofillValue(AutofillValue.forText(box.value));
            }
        }

        @Override
        public void autofill(SparseArray<AutofillValue> values) {
            if (values == null) return;
            for (int i = 0; i < values.size(); i++) {
                int id = values.keyAt(i);
                AutofillValue value = values.valueAt(i);
                VirtualBox box = findBox(id);
                if (box == null) continue;
                // Ay ve Yıl açılır kutuları dışarıdan doldurmayı reddeder.
                if (!box.writable) {
                    rejectedCount++;
                    continue;
                }
                if (value != null && value.isText()) {
                    box.value = value.getTextValue().toString();
                }
            }
            invalidate();
            listener.onChanged(summary());
        }

        private VirtualBox findBox(int id) {
            for (VirtualBox box : boxes) {
                if (box.id == id) return box;
            }
            return null;
        }

        String summary() {
            return "SONUC takma=" + alias.value
                    + " sahip=" + holder.value
                    + " numara=" + number.value
                    + " ay=" + month.value
                    + " yil=" + year.value
                    + " kod=" + cvv.value
                    + " red=" + rejectedCount;
        }
    }
}
