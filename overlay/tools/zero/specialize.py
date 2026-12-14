"""Specialize the pinned OpenJDK Mobile Zero interpreter at build time."""
import sys
from pathlib import Path

# Intrinsic IDs are set by HotSpot for the exact bootstrap method signatures.
def math_paths():
    cases=[]
    def add(name,kind,arity,expr):
        width=2 if kind in ('DOUBLE','LONG') else 1
        delta=width*(1-arity)
        args=[f'STACK_{kind}({-1-i*width})' for i in reversed(range(arity))]
        cases.append('case vmIntrinsics::_'+name+': {')
        for x,reader in zip('abc',args):
            cases.append(f'  const auto {x} = {reader};')
        cases.append(f'  SET_STACK_{kind}(({expr}), {delta-1});')
        cases.append(f'  UPDATE_PC_AND_TOS_AND_CONTINUE(3, {delta});')
        cases.append('}')
    # Preserve -0, NaN and signed wraparound exactly. Bit casts use
    # clang builtins so neither aliasing nor a numeric conversion is involved.
    for tag,kind,integer,ft,it,canonical in [
            ('F','FLOAT','INT','float','int','0x7fc00000'),
            ('D','DOUBLE','LONG','double','long','0x7ff8000000000000LL')]:
        pos=-1 if tag=='F' else -2
        suffix='f' if tag=='F' else ''
        for name,op in [('min','<'),('max','>')]:
            tie='a' if name=='min' else 'b'
            other='b' if name=='min' else 'a'
            add(name+tag,kind,2,
                f'__builtin_isnan(a) ? a : __builtin_isnan(b) ? b : a==b ? '
                f'(__builtin_signbit(a) ? {tie} : {other}) : a {op} b ? a : b')
        add(tag.lower()+'copySign',kind,2,f'__builtin_copysign{suffix}(a,b)')
        add(tag.lower()+'signum',kind,1,
            f'a==0 || __builtin_isnan(a) ? a : __builtin_copysign{suffix}(1.0{suffix},a)')
        for name,src,dst,expr in [
            (ft+'IsFinite',kind,'INT','__builtin_isfinite(a) ? 1 : 0'),
            (ft+'IsInfinite',kind,'INT','__builtin_isinf(a) ? 1 : 0'),
            (ft+'ToRaw'+it.title()+'Bits',kind,integer,f'__builtin_bit_cast(j{it},a)'),
            (ft+'To'+it.title()+'Bits',kind,integer,f'__builtin_isnan(a) ? {canonical} : __builtin_bit_cast(j{it},a)'),
            (it+'BitsTo'+ft.title(),integer,kind,f'__builtin_bit_cast(j{ft},a)')]:
            delta=pos+1 if dst=='INT' else 0
            cases.append(f'''case vmIntrinsics::_{name}: {{
              const auto a=STACK_{src}(-1);
              SET_STACK_{dst}(({expr}), {delta-1});
              UPDATE_PC_AND_TOS_AND_CONTINUE(3, {delta});
            }}''')
    add('rint','DOUBLE',1,'__builtin_roundeven(a)')
    for kind,tag,bits in [('INT','i',32),('LONG','l',64)]:
        unsigned=f'uint{bits}_t'
        signed='jint' if bits==32 else 'jlong'
        width=bits//32
        add(tag+'abs',kind,1,f'a<0 ? ({signed})(0-({unsigned})a) : a')
        for name,expr in [('divideUnsigned','a/b'),('remainderUnsigned','a%b'),
                          ('compareUnsigned','(a>b)-(a<b)')]:
            compare=name=='compareUnsigned'
            delta=1-2*width if compare else -width
            guard='' if compare else 'if (b==0) break;'
            result='INT' if compare else kind
            cases.append(f'''case vmIntrinsics::_{name}_{tag}: {{
              const {unsigned} a=STACK_{kind}({-1-width}), b=STACK_{kind}(-1);
              {guard}
              SET_STACK_{result}(({expr}), {delta-1});
              UPDATE_PC_AND_TOS_AND_CONTINUE(3, {delta});
            }}''')
        for op in ['add','subtract','multiply','increment','decrement','negate']:
            binary=op in ('add','subtract','multiply')
            delta=-width if binary else 0
            fn=dict(add='add',subtract='sub',multiply='mul',increment='add',decrement='sub',negate='sub')[op]
            args='a,b' if binary else ('0,a' if op=='negate' else 'a,1')
            cases.append(f'''case vmIntrinsics::_{op}Exact{tag.upper()}: {{
              const {signed} a=STACK_{kind}({delta-1});
              {('const '+signed+' b=STACK_'+kind+'(-1);') if binary else ''}
              {signed} value;
              if (__builtin_{fn}_overflow({args},&value)) break;
              SET_STACK_{kind}(value,{delta-1});
              UPDATE_PC_AND_TOS_AND_CONTINUE(3,{delta});
            }}''')
    # ARM64 smulh/umulh for the exact Java 25 two-long intrinsics.
    add('multiplyHigh','LONG',2,'(jlong)(((__int128)a * (__int128)b) >> 64)')
    add('unsignedMultiplyHigh','LONG',2,'(jlong)(((unsigned __int128)(uint64_t)a * (uint64_t)b) >> 64)')
    for suffix,kind in [('D','DOUBLE'),('F','FLOAT')]:
        add('fma'+suffix,kind,3,'__builtin_fma'+('f' if suffix=='F' else '')+'(a,b,c)')
        add(suffix.lower()+'abs',kind,1,'__builtin_fabs'+('f' if suffix=='F' else '')+'(a)')
    for name,op in [('dsqrt','sqrt'),('floor','floor'),('ceil','ceil')]:
        add(name,'DOUBLE',1,'__builtin_'+op+'(a)')
    for kind,tag in [('INT','i'),('LONG','l')]:
        ll='' if tag=='i' else 'll'
        bits='32' if tag=='i' else '64'
        suffix='' if tag=='i' else 'L'
        for op,cmp in [('min','<'),('max','>')]:
            add(op+suffix,kind,2,'a '+cmp+' b ? a : b')
        add('reverseBytes_'+tag,kind,1,'__builtin_bswap'+bits+'(a)')
        add('reverse_'+tag,kind,1,'__builtin_bitreverse'+bits+'(a)')
        for name,op in [('bitCount','popcount'),('numberOfLeadingZeros','clz'),('numberOfTrailingZeros','ctz')]:
            # All three return one int, even for a two-slot long argument.
            value='__builtin_'+op+ll+'(a)'
            if op!='popcount': value='a == 0 ? '+bits+' : '+value
            pos=-1 if tag=='i' else -2
            cases.append(f'''case vmIntrinsics::_{name}_{tag}: {{
              const auto a=STACK_{kind}(-1);
              SET_STACK_INT(({value}), {pos});
              UPDATE_PC_AND_TOS_AND_CONTINUE(3, {pos+1});
            }}''')
    return '''
          if (!JVMTI_ENABLED && opcode == Bytecodes::_invokestatic &&
              callee->intrinsic_id() != vmIntrinsics::_none &&
              !callee->is_synchronized() && !SafepointMechanism::should_process(THREAD)) {
            switch (callee->intrinsic_id()) {
            '''+'\n            '.join(cases)+'''
            default: break;
            }
          }
'''

def getters(advance):
    # Only resolved, nonvolatile, exact instance getters; preserve normal
    # resolution, barriers, instrumentation and safepoint behavior.
    return '''
        if (!JVMTI_ENABLED && UseFastAccessorMethods && callee->code_size()==5 &&
            !callee->is_static() && !callee->is_synchronized() && callee->is_getter() &&
            !SafepointMechanism::should_process(THREAD)) {
          oop receiver=STACK_OBJECT(-1);
          u2 field_index=Bytes::get_native_u2(callee->code_base()+2);
          ResolvedFieldEntry* field=callee->constants()->cache()->resolved_field_entry_at(field_index);
          if (receiver!=nullptr && field->is_resolved(Bytecodes::_getfield) && !field->is_volatile()) {
            const int off=field->field_offset();
            switch (field->tos_state()) {
''' + ''.join(f'''              case {state}tos: {{
                SET_STACK_{kind}(receiver->{access}_field(off), {delta-1});
                UPDATE_PC_AND_TOS_AND_CONTINUE({advance}, {delta});
              }}
''' for state,kind,access,delta in [
    ('i','INT','int',0),('f','FLOAT','float',0),('a','OBJECT','obj',0),
    ('l','LONG','long',1),('d','DOUBLE','double',1),('b','INT','byte',0),
    ('c','INT','char',0),('s','INT','short',0)])+'''
              default: break;
            }
          }
        }
'''

def fuse_loads(src):
    # Verified bytecode always has a successor after a load. Fuse only
    # non-throwing operations, preserving separate entry points for branches.
    for tag,kind in [('i','INT'),('l','LONG'),('f','FLOAT'),('d','DOUBLE')]:
        integral=tag in 'il'
        cast={'i':'uint32_t','l':'uint64_t'}.get(tag)
        ops=[('add','+'),('sub','-'),('mul','*')]
        if integral: ops.extend([('and','&'),('or','|'),('xor','^')])
        else: ops.append(('div','/'))
        for size,slot in [(2,'pc[1]'),(1,'num')]:
            label=('CASE(_fast_iload):' if tag=='i' else f'CASE(_{tag}load):') if size==2 else f'CASE(_{tag}load_##num):'
            assert src.count(label)==1,label
            lines=['if (!JVMTI_ENABLED) {',f' switch (pc[{size}]) {{']
            for name,op in ops:
                left=f'STACK_{kind}(-1)'
                right=f'LOCALS_{kind}({slot})'
                if cast:
                    left=f'({cast})'+left
                    right=f'({cast})'+right
                lines.extend([f' case Bytecodes::_{tag}{name}: {{',
                    f'   SET_STACK_{kind}(({left} {op} {right}), -1);',
                    f'   UPDATE_PC_AND_TOS_AND_CONTINUE({size+1}, 0);',' }'])
            lines.extend([' default: break;', ' }','}'])
            # Float and int loads share a default handler. Keep each fast
            # path separate to prevent double probing for the int case.
            if tag=='i':
                lines.extend([f'SET_STACK_SLOT(LOCALS_SLOT({slot}), 0);',
                              f'UPDATE_PC_AND_TOS_AND_CONTINUE({size}, 1);'])
            join=' '+chr(92)+chr(10) if size==1 else chr(10)
            src=src.replace(label,label+join+join.join('          '+l for l in lines))
    return src

def patch(src):
    src=fuse_loads(src)
    for start,end,advance in [('_invokevirtual','CASE(_newarray)',3),
                              ('_fast_invokevfinal','DEFAULT:',3),
                              ('_invokeinterface','CASE(_invokevirtual)',5)]:
        i=src.index('CASE('+start+'):')
        j=src.index(end,i)
        block=src[i:j]
        msg='istate->set_msg(call_method);'
        call='istate->set_callee(callee);'
        assert block.count(msg)==1 and block.count(call)==(2 if advance==5 else 1)
        block=block.replace(msg,'')
        fast=(math_paths() if start=='_invokevirtual' else '')+getters(advance)
        block=block.replace(call,fast+'\n        '+msg+'\n        '+call)
        src=src[:i]+block+src[j:]
    return src

if __name__=='__main__':
    path=Path(sys.argv[1])
    path.write_text(patch(path.read_text()))
