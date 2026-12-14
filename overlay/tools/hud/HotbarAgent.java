package ch1ld;

import java.lang.classfile.*;
import java.lang.classfile.instruction.ReturnInstruction;
import java.lang.classfile.instruction.InvokeInstruction;
import java.lang.constant.*;
import java.lang.instrument.*;
import java.security.ProtectionDomain;

// Ch1ld 26.4 UI adapter. The installed game archive stays untouched.
public final class HotbarAgent implements ClassFileTransformer {
    private static final boolean ZERO=Boolean.getBoolean("ch1ld.zero");
    private static final ClassDesc BRIDGE = ClassDesc.of("net.kdt.pojavlaunch.ClientState");
    private static final MethodTypeDesc CALL = MethodTypeDesc.of(ConstantDescs.CD_void, ConstantDescs.CD_Object);
    public static void premain(String args, Instrumentation instrumentation) {
        instrumentation.addTransformer(new HotbarAgent());
    }
    private static byte[] palette(byte[] bytes) {
        // Only the audited 26.4 class. Never bypass a modded implementation.
        try {
            byte[] hash=java.security.MessageDigest.getInstance("SHA-256").digest(bytes);
            if (!java.util.HexFormat.of().formatHex(hash).equals(
                    "52633a8a86ec91d805c7e8c615b4e3ab81926b7eb73286969cf22045738fc2a9")) return bytes;
        } catch (java.security.NoSuchAlgorithmException unavailable) { return bytes; }
        ClassFile cf=ClassFile.of();
        ClassDesc storage=ClassDesc.of("net.minecraft.util.SimpleBitStorage");
        return cf.transformClass(cf.parse(bytes), (builder,element) -> {
            if (element instanceof MethodModel method) {
                boolean pack=method.methodName().equalsString("<init>") && method.methodType().equalsString("(II[I)V");
                boolean unpack=method.methodName().equalsString("unpack") && method.methodType().equalsString("([I)V");
                if(pack || unpack) {
                    builder.transformMethod(method, MethodTransform.transformingCode(new CodeTransform() {
                        private void route(CodeBuilder b) {
                            b.aload(0).getfield(storage,"data",ClassDesc.ofDescriptor("[J"))
                             .aload(pack?3:1)
                             .aload(0).getfield(storage,"size",ConstantDescs.CD_int)
                             .aload(0).getfield(storage,"bits",ConstantDescs.CD_int)
                             .ldc(pack?1:0)
                             .invokestatic(ClassDesc.of("net.kdt.pojavlaunch.ZeroPalette"),"apply",
                                 MethodTypeDesc.ofDescriptor("([J[IIIZ)Z"))
                             .ifThen(t -> t.return_());
                        }
                        public void atStart(CodeBuilder b) { if(unpack)route(b); }
                        public void accept(CodeBuilder b,CodeElement e) {
                            b.with(e);
                            if(pack && e instanceof InvokeInstruction call && call.opcode()==Opcode.INVOKESPECIAL
                                    && call.name().equalsString("<init>") && call.type().equalsString("(II)V"))
                                route(b);
                        }
                    }));
                    return;
                }
            }
            builder.with(element);
        });
    }
    @Override public byte[] transform(ClassLoader loader, String name, Class<?> type,
                                      ProtectionDomain domain, byte[] bytes) {
        if (ZERO && "net/minecraft/util/SimpleBitStorage".equals(name)) bytes=palette(bytes);
        // 26.4 packed UV is exactly one native int on little-endian arm64.
        if (ZERO && "com/mojang/blaze3d/vertex/BufferBuilder".equals(name)
                && java.nio.ByteOrder.nativeOrder()==java.nio.ByteOrder.LITTLE_ENDIAN) {
            ClassFile cf=ClassFile.of();
            return cf.transformClass(cf.parse(bytes),ClassTransform.transformingMethodBodies(
                (b,e) -> {
                    if (e instanceof InvokeInstruction call && call.opcode()==Opcode.INVOKESTATIC
                            && call.owner().asInternalName().equals(name)
                            && call.name().equalsString("putPackedUv") && call.type().equalsString("(JI)V"))
                        b.invokestatic(ClassDesc.of("org.lwjgl.system.MemoryUtil"),"memPutInt",call.typeSymbol());
                    else b.with(e);
                }));
        }
        if (ZERO && name!=null && name.startsWith("net/minecraft/") && switch(name.substring(name.lastIndexOf('/')+1)) {
            case "DensityBuffer","DataLayer","LightEngine","Aquifer$NoiseBasedAquifer","BlendingData",
                 "SimpleBitStorage","BlockTintCache$CacheData","SplineFunction$PointSplineInput","OreFeature" -> true;
            default -> false;
        }) {
            ClassFile cf=ClassFile.of();
            return cf.transformClass(cf.parse(bytes),ClassTransform.transformingMethodBodies(
                (b,e) -> {
                    if (e instanceof InvokeInstruction call && call.name().equalsString("fill")
                        && call.owner().asInternalName().equals("java/util/Arrays")
                        && switch(call.type().stringValue()) {
                            case "([FF)V","([FIIF)V","([BB)V","([BIIB)V","([II)V","([IIII)V","([JJ)V","([JIIJ)V" -> true;
                            default -> false;
                        }) {
                        b.invokestatic(ClassDesc.of("net.kdt.pojavlaunch.ZeroBulk"),"fill",call.typeSymbol());
                    } else b.with(e);
                }));
        }
        if (ZERO && "net/minecraft/world/level/levelgen/synth/PerlinNoise".equals(name)) {
            ClassFile cf=ClassFile.of();
            String pkg="Lnet/minecraft/world/level/levelgen/densityfunction/";
            String signature="("+pkg+"DensityBuffer;"+pkg+"DensityVolume;DDF)V";
            return cf.transformClass(cf.parse(bytes), ClassTransform.transformingMethodBodies(
                m -> m.methodName().equalsString("addToVolume") && m.methodType().equalsString(signature),
                new CodeTransform() {
                    public void atStart(CodeBuilder b) {
                        b.aload(0).aload(1).aload(2).dload(3).dload(5).fload(7)
                            .invokestatic(ClassDesc.of("net.kdt.pojavlaunch.ZeroVolume"),"add",
                              MethodTypeDesc.ofDescriptor("(Ljava/lang/Object;Ljava/lang/Object;Ljava/lang/Object;DDF)Z"))
                            .ifThen(t -> t.return_());
                    }
                    public void accept(CodeBuilder b,CodeElement e) { b.with(e); }
                }));
        }
        if ("com/mojang/blaze3d/platform/TextInputManager".equals(name)) {
            ClassFile cf = ClassFile.of();
            return cf.transformClass(cf.parse(bytes), ClassTransform.transformingMethodBodies(
                method -> method.methodName().equalsString("startTextInput") || method.methodName().equalsString("stopTextInput"),
                (b,e) -> {
                    if (e instanceof InvokeInstruction call && call.type().equalsString("(J)Z")) {
                        if (call.name().equalsString("SDL_StartTextInput")) {
                            b.invokestatic(BRIDGE,"deferKeyboard",MethodTypeDesc.ofDescriptor("(J)Z"));
                            return;
                        }
                        if (call.name().equalsString("SDL_StopTextInput"))
                            b.invokestatic(BRIDGE,"hideKeyboard",MethodTypeDesc.ofDescriptor("()V"));
                    }
                    b.with(e);
                }));
        }
        if ("net/minecraft/client/gui/screens/inventory/AbstractContainerScreen".equals(name)) {
            ClassFile cf = ClassFile.of();
            return cf.transformClass(cf.parse(bytes), ClassTransform.transformingMethodBodies(
                method -> method.methodName().equalsString("mouseClicked")
                    && method.methodType().equalsString("(Lnet/minecraft/client/input/MouseButtonEvent;Z)Z"),
                new CodeTransform() {
                    public void atStart(CodeBuilder b) {
                        b.aload(0).aload(1).invokestatic(BRIDGE,"chooseAmount",
                            MethodTypeDesc.ofDescriptor("(Ljava/lang/Object;Ljava/lang/Object;)Z"))
                            .ifThen(t -> t.iconst_1().ireturn());
                    }
                    public void accept(CodeBuilder b, CodeElement e) { b.with(e); }
                }));
        }
        if (!"net/minecraft/client/gui/Hud".equals(name)) return null;
        ClassFile cf = ClassFile.of();
        return cf.transformClass(cf.parse(bytes), ClassTransform.transformingMethodBodies(
            method -> method.methodName().equalsString("extractHotbarAndDecorations")
                && method.methodType().equalsString("(Lnet/minecraft/client/gui/GuiGraphicsExtractor;)V"),
            new CodeTransform() {
                public void atStart(CodeBuilder b) {
                    b.aload(1).invokestatic(BRIDGE,"pushBar",CALL);
                }
                public void accept(CodeBuilder b, CodeElement e) {
                    if (e instanceof ReturnInstruction) b.aload(1).invokestatic(BRIDGE,"popBar",CALL);
                    b.with(e);
                }
            }));
    }
}
