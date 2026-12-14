import java.util.*;
import net.kdt.pojavlaunch.utils.MCOptionUtils;
class CheckOptions {
    public static void main(String[] args) throws Exception {
        var field=MCOptionUtils.class.getDeclaredField("mLineList");
        field.setAccessible(true);
        var options=new ArrayList<>(List.of("maxFps:120","renderDistance:2","particles:1","entityDistanceScaling:0.75","key_key.jump:key.keyboard.space"));
        field.set(null,options);
        MCOptionUtils.zeroDefaults();
        var initial=new ArrayList<>(options);
        MCOptionUtils.zeroDefaults();
        if (!initial.equals(options) || !options.containsAll(List.of("maxFps:30","particles:2",
                "entityDistanceScaling:0.75","renderDistance:2","key_key.jump:key.keyboard.space",
                "renderClouds:\"false\"","ao:false"))) throw new AssertionError(options);
    }
}
