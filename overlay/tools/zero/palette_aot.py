"""Lower only our two trusted Java word kernels, never user or game bytecode.
The JNI driver bounds all indices. Branches must have an empty operand stack.
"""
import re, subprocess, sys
from pathlib import Path

def lower(code, name):
    sig = ('long pack(int[], int, int, int, long)' if name=='pack' else
           'void unpack(int[], int, int, int, long, long)')
    body=code.split('private static '+sig+';',1)[1].split('\n\n',1)[0]
    ins=re.findall(r'^\s*(\d+):\s+(\w+)(.*)$',body,re.M)
    assert ins
    output=['static inline '+('uint64_t' if name=='pack' else 'void')+
            ' aot_'+name+'(jint *v0,uint32_t v1,uint32_t v2,uint32_t v3,uint64_t v4'+
            (') { uint64_t v6;' if name=='pack' else ',uint64_t v6) {')+' uint32_t v8;']
    stack=[]
    targets=set()
    for pc,op,arg in ins:
        if op.startswith(('goto','if_')):targets.add(arg.strip())
    assert targets.issubset({p for p,_,_ in ins})
    for pc,op,arg in ins:
        arg=arg.strip()
        if pc in targets:
            assert not stack
            output.append('L'+pc+': ;')
        m=re.fullmatch(r'[ial](load|store)(?:_(\d))?',op)
        if m:
            var='v'+(m[2] or arg)
            if m[1]=='load':stack.append(var)
            else:output.append(var+'='+stack.pop()+';')
        elif op in ('iconst_0','lconst_0'):stack.append('0')
        elif op=='iinc':
            assert arg=='8, 1'
            output.append('++v8;')
        elif op=='iaload':
            index=stack.pop()
            stack.append('((uint32_t)'+stack.pop()+'['+index+'])')
        elif op=='iastore':
            value,index,array=stack.pop(),stack.pop(),stack.pop()
            output.append(array+'['+index+']=(jint)('+value+');')
        elif op in ('i2l','l2i'):
            cast='uint64_t' if op=='i2l' else 'uint32_t'
            stack.append('(('+cast+')'+stack.pop()+')')
        elif op in ('iadd','imul','land','lor','lushr','lshl'):
            symbol=dict(iadd='+',imul='*',land='&',lor='|',lushr='>>',lshl='<<')[op]
            b,a=stack.pop(),stack.pop()
            stack.append('('+a+symbol+b+')')
        elif op=='if_icmpge':
            b,a=stack.pop(),stack.pop()
            output.append('if ('+a+'>='+b+') goto L'+arg+';')
            assert not stack
        elif op=='goto':
            assert not stack
            output.append('goto L'+arg+';')
        elif op=='lreturn':output.append('return '+stack.pop()+';')
        elif op=='return':output.append('return;')
        else: raise ValueError((pc,op,arg))
    assert not stack
    return '\n'.join(output+['}'])

if __name__=='__main__':
    code=subprocess.check_output([sys.argv[1],'-classpath',sys.argv[2],'-p','-c',
        'net.kdt.pojavlaunch.ZeroPalette'],text=True)
    for name in ('pack','unpack'): print(lower(code,name))
