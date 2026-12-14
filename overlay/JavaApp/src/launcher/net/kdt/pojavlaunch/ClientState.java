package net.kdt.pojavlaunch;

import java.lang.reflect.*;
import java.util.List;
import java.util.concurrent.Executor;
import java.util.concurrent.atomic.AtomicBoolean;

// Ch1ld Launcher 1.0.1: read 26.4 state on the client thread, never the UI thread.
public final class ClientState implements Runnable {
    private static Method pose, push, shift, pop;
    private static Object pushed;
    private static int lift;
    private static boolean poseFailed;
    private String geometry = "";
    private long pausedDevice;
    private boolean muted;

    // Only the HUD's bottom cluster uses this matrix. Menus and the crosshair
    // retain their real screen coordinates.
    public static void pushBar(Object graphics) {
        if (lift == 0 || poseFailed) return;
        try {
            if (pose == null) {
                pose = graphics.getClass().getMethod("pose");
                Class<?> stack = pose.getReturnType();
                push = stack.getMethod("pushMatrix");
                shift = stack.getMethod("translate",float.class,float.class);
                pop = stack.getMethod("popMatrix");
            }
            Object matrix = pose.invoke(graphics);
            push.invoke(matrix);
            pushed = matrix;
            shift.invoke(matrix,0f,(float)-lift);
        } catch (Exception e) {
            popBar(graphics);
            poseFailed = true;
            System.err.println("[Ch1ld] HUD unavailable: "+e);
        }
    }
    public static void popBar(Object graphics) {
        if (pushed == null) return;
        try { pop.invoke(pushed); }
        catch (Exception e) { poseFailed = true; }
        finally { pushed = null; }
    }

    private Method getWindow, guiWidth, guiHeight;
    private void layoutBar() throws Exception {
        if (getWindow==null) getWindow=game.getClass().getMethod("getWindow");
        Object window=getWindow.invoke(game);
        if (guiWidth==null || guiHeight==null) {
            guiWidth=window.getClass().getMethod("getGuiScaledWidth");
            guiHeight=window.getClass().getMethod("getGuiScaledHeight");
        }
        int w=(Integer)guiWidth.invoke(window);
        int h=(Integer)guiHeight.invoke(window);
        String inset = (String)hint.invoke(null,"CH1LD_BAR_INSET");
        if (w<=0 || h<=0 || inset==null) return;
        lift = poseFailed ? 0 : Math.round(h*Float.parseFloat(inset));
        String dimensions = w+","+h+","+lift;
        if (!geometry.equals(dimensions)) {
            publish.invoke(null,"CH1LD_BAR_SIZE",dimensions);
            geometry=dimensions;
        }
    }

    private void syncSound() throws Exception {
        boolean home = "1".equals(hint.invoke(null,"CH1LD_IN_HOME"));
        if (home == muted) return;
        try {
            Class<?> alc = loader.loadClass("org.lwjgl.openal.ALC10");
            long context = (Long)alc.getMethod("alcGetCurrentContext").invoke(null);
            long device = context == 0 ? 0 : (Long)alc.getMethod("alcGetContextsDevice",long.class).invoke(null,context);
            if (device==0 || (!home && pausedDevice==0)) throw new IllegalStateException();
            if (home || device==pausedDevice) {
                Class<?> soft=loader.loadClass("org.lwjgl.openal.SOFTPauseDevice");
                soft.getMethod(home ? "alcDevicePauseSOFT" : "alcDeviceResumeSOFT",long.class).invoke(null,device);
            }
            pausedDevice = home ? device : 0;
        } catch (Exception | LinkageError unavailable) {
            Object sound=game.getClass().getMethod("getSoundManager").invoke(game);
            Class<?> source=loader.loadClass("net.minecraft.sounds.SoundSource");
            Object master=source.getField("MASTER").get(null);
            if (home) sound.getClass().getMethod("updateCategoryVolume",source,float.class).invoke(sound,master,0f);
            else sound.getClass().getMethod("refreshCategoryVolume",source).invoke(sound,master);
        }
        muted=home;
        publish.invoke(null,"CH1LD_AUDIO",home ? "muted" : "restored");
    }
    private final Object game;
    private final Field player, gui, flying;
    private final Method screen, getAbilities, creative, grounded, water, climbable, fps, publish, hint;
    private final AtomicBoolean queued = new AtomicBoolean();
    private boolean airborne, hadWorld, reported;
    private Method inside, support, block;
    private Object scaffold;
    private boolean triedScaffold;

    private int ascentMode(Object p) throws ReflectiveOperationException {
        if (p==null) return 0;
        if (Boolean.TRUE.equals(water.invoke(p))) return 1;
        if (!triedScaffold) {
            triedScaffold=true;
            try {
                inside=player.getType().getMethod("getInBlockState");
                support=player.getType().getMethod("getBlockStateOn");
                block=inside.getReturnType().getMethod("getBlock");
                scaffold=loader.loadClass("net.minecraft.world.level.block.Blocks").getField("SCAFFOLDING").get(null);
            } catch (ReflectiveOperationException | LinkageError ex) { report(ex); }
        }
        boolean ladder=Boolean.TRUE.equals(climbable.invoke(p));
        if(scaffold!=null && (block.invoke(inside.invoke(p))==scaffold ||
           (!ladder && Boolean.TRUE.equals(grounded.invoke(p)) && block.invoke(support.invoke(p))==scaffold))) return 3;
        return ladder?2:0;
    }
    private int ascent, stable, lastFps = -1, homeSequence;
    private long lastSample;
    private Object boundButton, lastTitle;
    private long nextTitleCheck;
    private final ClassLoader loader;

    private ClientState(ClassLoader cl) throws Exception {
        loader = cl;
        Class<?> mc = cl.loadClass("net.minecraft.client.Minecraft");
        game = mc.getMethod("getInstance").invoke(null);
        player = mc.getField("player");
        gui = mc.getField("gui");
        screen = gui.getType().getMethod("screen");
        getAbilities = player.getType().getMethod("getAbilities");
        creative = player.getType().getMethod("isCreative");
        climbable = player.getType().getMethod("onClimbable");
        water = player.getType().getMethod("isInWater");
        grounded = player.getType().getMethod("onGround");
        flying = getAbilities.getReturnType().getField("flying");
        fps = mc.getMethod("getFps");
        Class<?> hints = cl.loadClass("org.lwjgl.sdl.SDLHints");
        publish = hints.getMethod("SDL_SetHint", CharSequence.class, CharSequence.class);
        hint = hints.getMethod("SDL_GetHint", CharSequence.class);
    }

    static void start(final ClassLoader loader, final Thread render) {
        Thread worker = new Thread(new Runnable() {
            public void run() {
                try {
                    while (render.isAlive()) {
                        Thread.sleep(Boolean.getBoolean("ch1ld.zero") ? 1500 : 500);
                        boolean ready = false;
                        for (StackTraceElement f : render.getStackTrace()) {
                            if ("net.minecraft.client.Minecraft".equals(f.getClassName()) &&
                                "run".equals(f.getMethodName())) { ready = true; break; }
                        }
                        if (!ready) continue;
                        ClientState state = new ClientState(loader);
                        active = state;
                        RuntimeProbe.timing("client ready");
                        Executor client = (Executor) state.game;
                        System.out.println("[Ch1ld] client state ready at "+(System.nanoTime()-PojavLauncher.launchStart)/1000000L+" ms");
                        int ticks=0;
                        boolean measure=Boolean.getBoolean("ch1ld.zero");
                        java.util.Map<String,Integer> samples=new java.util.HashMap<>();
                        while (render.isAlive()) {
                            if (measure && ticks<3000 && ticks%11==0) {
                                for (StackTraceElement f:render.getStackTrace()) {
                                    String name=f.getClassName();
                                    if (name.startsWith("net.minecraft.") || name.startsWith("com.mojang.") || name.startsWith("org.joml.")) {
                                        String key=name+"."+f.getMethodName();
                                        Integer old=samples.get(key);
                                        samples.put(key,old==null?1:old+1);
                                        break;
                                    }
                                }
                                if (ticks%600>=589) {
                                    for(int i=0;i<5 && !samples.isEmpty();i++) {
                                        String top=null;
                                        for(String k:samples.keySet())
                                            if(top==null || samples.get(k)>samples.get(top)) top=k;
                                        RuntimeProbe.timing("render samples "+samples.remove(top)+" "+top);
                                    }
                                    samples.clear();
                                }
                            }
                            if (measure && ++ticks % 43==0 && ticks<=2580) {
                                StackTraceElement[] frames=render.getStackTrace();
                                if (frames.length>0)
                                    RuntimeProbe.timing("render "+frames[0]+" / "+frames[Math.min(4,frames.length-1)]);
                            }
                            if (state.queued.compareAndSet(false,true)) client.execute(state);
                            Thread.sleep(100);
                        }
                        return;
                    }
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                } catch (Exception | LinkageError e) {
                    System.err.println("[Ch1ld] client state unavailable: " + e);
                }
            }
        }, "Ch1ld input state");
        worker.setDaemon(true);
        worker.start();
    }

    private static volatile ClientState active;
    private long keyboardWindow;
    private int sequence;
    private Pick pending;
    private static final class Pick {
        Object view, widget, slot, menu, snapshot;
        boolean catalog;
        int id, max, count;
    }
    private void set(String key,String value) throws Exception { publish.invoke(null,key,value); }
    private String get(String key) throws Exception { return (String)hint.invoke(null,key); }
    private static boolean openKeyboard(long window) throws Exception {
        return (Boolean)Class.forName("org.lwjgl.sdl.SDLKeyboard").getMethod("SDL_StartTextInput",long.class).invoke(null,window);
    }
    public static boolean deferKeyboard(long window) {
        ClientState c=active;
        try {
            if (c == null || !"1".equals(c.get("CH1LD_MANUAL"))) return openKeyboard(window);
            c.keyboardWindow=window;
            c.set("CH1LD_TYPE","0");
            c.set("CH1LD_FIELD","1");
            return true;
        } catch (Exception e) { if (c!=null) c.report(e); return false; }
    }
    public static void hideKeyboard() {
        ClientState c=active;
        if (c==null) return;
        c.keyboardWindow=0;
        try { c.set("CH1LD_FIELD","0"); } catch (Exception e) { c.report(e); }
    }
    public static boolean chooseAmount(Object view,Object event) {
        ClientState c=active;
        if (c==null) return false;
        try { return c.choose(view,event); }
        catch (Exception e) { c.report(e); return false; }
    }
    private static Method access(Class<?> cls,String name,Class<?>... params) throws Exception {
        Method m=cls.getDeclaredMethod(name,params);
        m.setAccessible(true);
        return m;
    }
    private static Object call(Object obj,String name) throws Exception {
        Method m=obj.getClass().getMethod(name);
        if (!Modifier.isPublic(m.getDeclaringClass().getModifiers())) m.setAccessible(true);
        return m.invoke(obj);
    }
    private static final String CONTAINERS="net.minecraft.client.gui.screens.inventory.";
    private boolean choose(Object view,Object event) throws Exception {
        if (pending!=null) return true;
        if (!"1".equals(get("CH1LD_PICKER")) || !(Boolean)call(event,"isLeftMouse")
                || (Integer)call(event,"modifiers")!=0) return false;
        Class<?> base=loader.loadClass(CONTAINERS+"AbstractContainerScreen");
        Pick r=new Pick();
        r.view=view;
        r.menu=call(view,"getMenu");
        if (!(Boolean)call(call(r.menu,"getCarried"),"isEmpty")) return false;
        r.widget=access(base,"getHoveredSlot").invoke(view);
        if (r.widget==null) return false;
        Class<?> widget=loader.loadClass("net.minecraft.client.gui.components.inventory.SlotWidget");
        r.slot=widget.getMethod("slot").invoke(r.widget);
        Class<?> slot=loader.loadClass("net.minecraft.world.inventory.Slot");
        Object user=player.get(game);
        if (user==null || !(Boolean)slot.getMethod("mayPickup",loader.loadClass("net.minecraft.world.entity.player.Player")).invoke(r.slot,user)) return false;
        if (view.getClass().getName().equals(CONTAINERS+"CreativeModeInventoryScreen"))
            r.catalog=(Boolean)access(view.getClass(),"isCreativeSlot",widget).invoke(view,r.widget);
        Object source=r.slot;
        if (source.getClass().getName().equals(CONTAINERS+"CreativeModeInventoryScreen$SlotWrapper")) {
            Field target=source.getClass().getDeclaredField("target");
            target.setAccessible(true);
            source=target.get(source);
        }
        if (!r.catalog && (slot.getField("container").get(source)!=call(user,"getInventory")
                || (Integer)slot.getMethod("getContainerSlot").invoke(source)>=36)) return false;
        Object stack=slot.getMethod("getItem").invoke(r.slot);
        r.count=(Integer)call(stack,"getCount");
        if (r.count<=0) return false;
        int limit=(Integer)call(stack,"getMaxStackSize");
        if (limit<1 || limit>99 || r.count>limit) return false;
        r.max=r.catalog ? limit : r.count;
        r.snapshot=call(stack,"copy");
        r.id=++sequence;
        double x=(Double)call(event,"x")/view.getClass().getField("width").getInt(view);
        double y=(Double)call(event,"y")/view.getClass().getField("height").getInt(view);
        Field skip=base.getDeclaredField("skipNextRelease");
        skip.setAccessible(true);
        skip.setBoolean(view,true);
        String label="物品";
        try {
            String title=(String)call(call(stack,"getHoverName"),"getString");
            if (title!=null && !title.isEmpty()) label=title.replace((char)0,' ').replace((char)10,' ').replace((char)13,' ');
        } catch (ReflectiveOperationException ignored) {}
        set("CH1LD_AMOUNT",r.id+","+r.max+","+x+","+y+","+label);
        pending=r;
        return true;
    }
    private void take(Pick r,int n) throws Exception {
        if (n<=0 || n>r.max || call(r.view,"getMenu")!=r.menu ||
                !(Boolean)call(call(r.menu,"getCarried"),"isEmpty")) return;
        Class<?> slot=loader.loadClass("net.minecraft.world.inventory.Slot");
        Object stack=slot.getMethod("getItem").invoke(r.slot);
        Class<?> item=stack.getClass();
        if (!(Boolean)item.getMethod("matches",item,item).invoke(null,stack,r.snapshot)) return;
        Class<?> input=loader.loadClass("net.minecraft.world.inventory.ContainerInput");
        Object pickup=input.getField("PICKUP").get(null);
        Class<?> widget=loader.loadClass("net.minecraft.client.gui.components.inventory.SlotWidget");
        Method click=access(loader.loadClass(CONTAINERS+"AbstractContainerScreen"),"slotClicked",widget,int.class,int.class,input);
        int index=slot.getField("index").getInt(r.slot);
        if (r.catalog) {
            if (!(Boolean)access(r.view.getClass(),"isCreativeSlot",widget).invoke(r.view,r.widget)) return;
            click.invoke(r.view,r.widget,index,0,pickup);
            Object cursor=call(r.menu,"getCarried");
            if (!(Boolean)call(cursor,"isEmpty") && (Boolean)item.getMethod("isSameItemSameComponents",item,item).invoke(null,stack,cursor))
                item.getMethod("setCount",int.class).invoke(cursor,n);
            return;
        }
        // Normal inventory uses vanilla pickup and one-at-a-time deposits only.
        int half=(r.count+1)/2;
        int held=n<=half ? half : r.count;
        click.invoke(r.view,r.widget,index,n<=half ? 1 : 0,pickup);
        while (held>n) {
            Object cursor=call(r.menu,"getCarried");
            if ((Integer)call(cursor,"getCount")!=held ||
                !(Boolean)item.getMethod("isSameItemSameComponents",item,item).invoke(null,r.snapshot,cursor)) break;
            click.invoke(r.view,r.widget,index,1,pickup);
            held--;
        }
    }
    private void syncInput() throws Exception {
        if (keyboardWindow!=0 && "1".equals(get("CH1LD_TYPE"))) {
            set("CH1LD_TYPE","0");
            openKeyboard(keyboardWindow);
        }
        Pick r=pending;
        if (r==null) return;
        boolean valid=screen.invoke(gui.get(game))==r.view && player.get(game)!=null;
        String result=get("CH1LD_TAKE");
        String prefix=r.id+",";
        if (valid && (result==null || !result.startsWith(prefix))) return;
        pending=null;
        set("CH1LD_AMOUNT","");
        if (valid) take(r,Integer.parseInt(result.substring(prefix.length())));
    }

    private Method vehicle, sleeping;
    private String ride = "";
    private void syncRide(Object p) throws Exception {
        String next = "";
        if (p != null) {
            if (vehicle == null) {
                sleeping = player.getType().getMethod("isSleeping");
                vehicle = player.getType().getMethod("getVehicle");
            }
            Object current = screen.invoke(gui.get(game));
            if (current != null && current.getClass().getSimpleName().equals("InBedChatScreen")
                    && Boolean.TRUE.equals(sleeping.invoke(p))) {
                next = "bed";
                if ("1".equals(hint.invoke(null,"CH1LD_WAKE"))) {
                    publish.invoke(null,"CH1LD_WAKE","0");
                    current.getClass().getMethod("onClose").invoke(current);
                }
            } else if (current == null) {
                Object mount = vehicle.invoke(p);
                if (mount != null) {
                    next = "seat";
                    for (Class<?> type = mount.getClass(); type != null; type = type.getSuperclass()) {
                        String name = type.getSimpleName();
                        if ("AbstractHorse".equals(name)) { next = "horse"; break; }
                        if ("AbstractBoat".equals(name)) { next = "boat"; break; }
                        if ("AbstractMinecart".equals(name)) { next = "cart"; break; }
                        if ("Pig".equals(name) || "Strider".equals(name)) { next = "other"; break; }
                    }
                }
            }
        }
        if (!ride.equals(next)) {
            publish.invoke(null,"CH1LD_WAKE","0");
            publish.invoke(null,"CH1LD_RIDE",next);
            ride = next;
        }
    }

    private void home() throws Exception {
        publish.invoke(null,"CH1LD_HOME",Integer.toString(++homeSequence));
    }

    // Keep the title screen alive behind the native launcher. Do not replace
    // the world's Save and Quit action or intercept shutdown during saving.
    private void bindQuit(Object title) throws Exception {
        List<?> controls = (List<?>) title.getClass().getMethod("children").invoke(title);
        if (boundButton != null && controls.contains(boundButton)) return;
        Class<?> button = loader.loadClass("net.minecraft.client.gui.components.Button");
        Class<?> translation = loader.loadClass("net.minecraft.network.chat.contents.TranslatableContents");
        Method message = button.getMethod("getMessage");
        Method contents = message.getReturnType().getMethod("getContents");
        for (Object control : controls) {
            if (!button.isInstance(control)) continue;
            Object text = contents.invoke(message.invoke(control));
            if (!translation.isInstance(text) ||
                    !"menu.quit".equals(translation.getMethod("getKey").invoke(text))) continue;
            Field action = button.getDeclaredField("onPress");
            action.setAccessible(true);
            Object callback = Proxy.newProxyInstance(loader,new Class<?>[]{action.getType()},
                new InvocationHandler() {
                    public Object invoke(Object proxy,Method method,Object[] args) {
                        if (method.getDeclaringClass() == Object.class) {
                            if ("equals".equals(method.getName())) return proxy == args[0];
                            if ("hashCode".equals(method.getName())) return System.identityHashCode(proxy);
                            return "Ch1ld home";
                        }
                        try { home(); } catch (Exception e) { report(e); }
                        return null;
                    }
                });
            action.set(control,callback);
            boundButton = control;
            System.out.println("[Ch1ld] title exit ready");
            break;
        }
    }

    private void report(Throwable e) {
        if (!reported) System.err.println("[Ch1ld] client state error: " + e);
        reported = true;
    }

    public void run() {
        try {
            try { syncSound(); } catch (Exception | LinkageError e) { report(e); }
            Object p = player.get(game);
            try { syncInput(); } catch (Exception | LinkageError e) { report(e); }
            try { syncRide(p); } catch (Exception | LinkageError e) { report(e); }
            int up=ascentMode(p);
            if (ascent!=up) {
                publish.invoke(null,"CH1LD_ASCENT",Integer.toString(up));
                ascent=up;
            }
            boolean flight = p != null && Boolean.TRUE.equals(creative.invoke(p))
                && flying.getBoolean(getAbilities.invoke(p)) && !Boolean.TRUE.equals(grounded.invoke(p));
            if (airborne != flight) {
                publish.invoke(null,"CH1LD_FLIGHT",flight ? "1" : "0");
                airborne = flight;
            }

            if (p != null) { if (!hadWorld) RuntimeProbe.timing("player available"); hadWorld = true; stable = 0; boundButton = null; lastTitle=null; }
            else {
                Object current = screen.invoke(gui.get(game));
                String name = current == null ? "" : current.getClass().getSimpleName();
                boolean title = "TitleScreen".equals(name);
                if (hadWorld && (title || "SelectWorldScreen".equals(name) || "JoinMultiplayerScreen".equals(name))) {
                    if (++stable >= 3) { hadWorld = false; home(); }
                } else stable = 0;
                if (title) {
                    long tick=System.nanoTime();
                    if (current!=lastTitle || tick>=nextTitleCheck) {
                        lastTitle=current;
                        nextTitleCheck=tick+(boundButton==null ? 250000000L : 1000000000L);
                        try { bindQuit(current); } catch (Exception | LinkageError e) { report(e); }
                    }
                } else { boundButton=null; lastTitle=null; }
            }
            long now = System.nanoTime();
            if (now-lastSample >= 1000000000L) {
                lastSample = now;
                try { layoutBar(); } catch (Exception | LinkageError e) { report(e); }
                if ("1".equals(hint.invoke(null,"CH1LD_SHOW_FPS"))) {
                    int value = ((Number)fps.invoke(game)).intValue();
                    if (value != lastFps) publish.invoke(null,"CH1LD_GAME_FPS",Integer.toString(value));
                    lastFps = value;
                } else lastFps = -1;
            }
        } catch (Exception | LinkageError e) { report(e); }
        finally { queued.set(false); }
    }
}
