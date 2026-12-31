package kataru.test;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.accessibilityservice.AccessibilityService;
import android.app.Instrumentation;
import android.app.UiAutomation;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Rect;
import android.media.AudioManager;
import android.os.ParcelFileDescriptor;
import android.os.PowerManager;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashSet;
import java.util.Set;
import java.util.function.BooleanSupplier;
import org.junit.Before;
import org.junit.BeforeClass;
import org.junit.Test;

/** What only a phone can show: that Android's browser paints an article, and that sound outlives the screen. */
public class PhoneTest {
  private static final Instrumentation TEST = InstrumentationRegistry.getInstrumentation();
  private static final UiAutomation PHONE = TEST.getUiAutomation();
  private static final Context APP = TEST.getTargetContext();

  /** scripts/phone-test brings these pictures along with the results. */
  private static final String PICTURES = "/sdcard/Download/pictures";

  @BeforeClass
  public static void startServer() throws IOException {
    new FakeServer(asset("article.html"), asset("tone.ogg"));
    shell("mkdir -p " + PICTURES);
    // Android would ask for it over the app's first screen.
    PHONE.grantRuntimePermission(APP.getPackageName(), "android.permission.POST_NOTIFICATIONS");
  }

  @Before
  public void openApp() {
    APP.startActivity(new Intent()
        .setClassName(APP, "kataru.Main")
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK));
  }

  @Test
  public void listShowsPosts() throws IOException {
    waitFor("一つ目の記事");
    waitFor("二つ目の記事");
    takePicture("list");
  }

  @Test
  public void articleIsPainted() throws IOException {
    press(waitFor("一つ目の記事"));
    AccessibilityNodeInfo text = waitFor("これは実機テスト用の記事です");
    Rect place = new Rect();
    text.getBoundsInScreen(place);
    // The browser says that the text is there even when it paints nothing.
    boolean isPainted = isSoon(() -> colorsIn(place) > 3);
    takePicture("article");
    assertTrue("nothing is painted at " + place, isPainted);
    assertTrue(PHONE.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK));
    waitFor("二つ目の記事");
  }

  @Test
  public void soundGoesOnWithScreenOff() throws IOException {
    AudioManager audio = APP.getSystemService(AudioManager.class);
    PowerManager power = APP.getSystemService(PowerManager.class);
    waitFor("一つ目の記事");
    press(waitFor("再生"));
    waitFor("止める");
    assertTrue("no sound", isSoon(audio::isMusicActive));
    takePicture("playing");
    try {
      shell("input keyevent KEYCODE_SLEEP");
      assertTrue("the screen stayed on", isSoon(() -> !power.isInteractive()));
      SystemClock.sleep(5000);
      assertFalse("the screen came back", power.isInteractive());
      assertTrue("the sound ended with the screen", audio.isMusicActive());
    } finally {
      shell("input keyevent KEYCODE_WAKEUP");
      shell("wm dismiss-keyguard");
    }
  }

  private static byte[] asset(String name) throws IOException {
    try (InputStream in = TEST.getContext().getAssets().open(name)) {
      return in.readAllBytes();
    }
  }

  /** Returns once the command has ended. */
  private static void shell(String command) throws IOException {
    try (InputStream said = new ParcelFileDescriptor.AutoCloseInputStream(PHONE.executeShellCommand(command))) {
      said.readAllBytes();
    }
  }

  private static void takePicture(String name) throws IOException {
    shell("screencap -p " + PICTURES + "/" + name + ".png");
  }

  private static boolean isSoon(BooleanSupplier isSo) {
    long end = SystemClock.uptimeMillis() + 20_000;
    while (SystemClock.uptimeMillis() < end) {
      if (isSo.getAsBoolean()) {
        return true;
      }
      SystemClock.sleep(200);
    }
    return false;
  }

  /** What shows these words, or is said to those who do not see it to be so called. */
  private static AccessibilityNodeInfo waitFor(String words) {
    AccessibilityNodeInfo[] found = new AccessibilityNodeInfo[1];
    boolean isThere = isSoon(() -> {
      found[0] = find(PHONE.getRootInActiveWindow(), words);
      return found[0] != null;
    });
    assertTrue("not on the screen: " + words + "\n" + outline(PHONE.getRootInActiveWindow(), ""), isThere);
    return found[0];
  }

  private static AccessibilityNodeInfo find(AccessibilityNodeInfo node, String words) {
    if (node == null) {
      return null;
    }
    if (node.isVisibleToUser() && (holds(node.getText(), words) || holds(node.getContentDescription(), words))) {
      return node;
    }
    for (int i = 0; i < node.getChildCount(); i++) {
      AccessibilityNodeInfo found = find(node.getChild(i), words);
      if (found != null) {
        return found;
      }
    }
    return null;
  }

  private static boolean holds(CharSequence text, String words) {
    return text != null && text.toString().contains(words);
  }

  /** All that is on the screen, for the words of a failure. */
  private static String outline(AccessibilityNodeInfo node, String indent) {
    if (node == null) {
      return "";
    }
    StringBuilder all = new StringBuilder(indent + node.getClassName() + " " + node.getText() + " "
        + node.getContentDescription() + "\n");
    for (int i = 0; i < node.getChildCount(); i++) {
      all.append(outline(node.getChild(i), indent + "  "));
    }
    return all.toString();
  }

  private static void press(AccessibilityNodeInfo node) {
    AccessibilityNodeInfo button = node;
    while (button != null && !button.isClickable()) {
      button = button.getParent();
    }
    assertNotNull("it takes no press: " + node, button);
    assertTrue(button.performAction(AccessibilityNodeInfo.ACTION_CLICK));
  }

  private static int colorsIn(Rect place) {
    Bitmap screen = PHONE.takeScreenshot();
    if (screen == null) {
      return 0;
    }
    Bitmap picture = screen.copy(Bitmap.Config.ARGB_8888, false);
    Set<Integer> colors = new HashSet<>();
    for (int x = Math.max(place.left, 0); x < Math.min(place.right, picture.getWidth()); x += 2) {
      for (int y = Math.max(place.top, 0); y < Math.min(place.bottom, picture.getHeight()); y += 2) {
        colors.add(picture.getPixel(x, y));
      }
    }
    return colors.size();
  }
}
