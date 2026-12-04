package la.ldb.atm_stock_app;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.util.Log;

import com.pos.sdk.printer.POIPrinterManager;
import com.pos.sdk.printer.models.BitmapPrintLine;
import com.pos.sdk.printer.models.PrintLine;
import com.pos.sdk.printer.models.TextPrintLine;

public class P10Printer {
    private static final String TAG = "P10Printer";

    public static String printImage(Context ctx, byte[] png) {
        Bitmap bmp = BitmapFactory.decodeByteArray(png, 0, png.length);
        if (bmp == null) return "decode failed";
        final POIPrinterManager pm = new POIPrinterManager(ctx);
        pm.open();
        int state = pm.getPrinterState();
        if (state == 4) { pm.close(); return "printer state 4 (no paper/busy)"; }
        pm.setPrintGray(5);
        pm.addPrintLine(new BitmapPrintLine(bmp, PrintLine.CENTER));
        pm.addPrintLine(new TextPrintLine("", 0, 80));
        pm.beginPrint(new POIPrinterManager.IPrinterListener() {
            @Override public void onStart() { Log.d(TAG, "start"); }
            @Override public void onFinish() { pm.close(); }
            @Override public void onError(int code, String msg) {
                Log.e(TAG, code + " " + msg); pm.close();
            }
        });
        return "ok";
    }
}
