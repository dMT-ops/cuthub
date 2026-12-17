import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import type { User, Session } from '@supabase/supabase-js';
import { queryClient } from '../queryClient';
import { supabase } from '../supabase';
import { authService } from '@/services/auth.service';
import { esquecerAreaAtual } from '@/lib/auth/areaAtual';
import type { Database } from '@/types/database.types';

type UsuarioPerfil = Database['public']['Tables']['usuario_perfil']['Row'];
type TipoUsuario = Database['public']['Enums']['tipo_usuario'];

interface AuthContextType {
  user: User | null;
  session: Session | null;
  perfil: UsuarioPerfil | null;
  barbeariaId: string | null;
  tipo: TipoUsuario | null;
  loading: boolean;
  /**
   * Mensagem de falha na **leitura** do perfil, distinta de "não tem perfil".
   * Enquanto isso não for nulo, o app não sabe quem é o usuário e não deve
   * deixá-lo operar — quem decide o que fazer com isso é o ProtectedRoute.
   */
  erroPerfil: string | null;
  /**
   * Se este usuário pode criar/editar dados de uma barbearia.
   *
   * Fonte única da verdade: antes, cada tela repetia `!barbeariaId` com um
   * `title` fixo dizendo "Admin não opera...", o que é falso para uma conta de
   * cliente ou para um perfil que simplesmente não carregou. O motivo agora
   * acompanha o booleano.
   */
  podeOperar: boolean;
  /** Por que não pode operar — texto pronto para exibir. `null` quando pode. */
  motivoBloqueio: string | null;
  /**
   * Se este usuário pode administrar quem tem acesso à barbearia.
   *
   * Mais estreito que `podeOperar`: o `gerente` opera o dia a dia mas não
   * mexe em acessos. Espelha o que as RPCs de gestão exigem no banco, para a
   * UI não oferecer um botão que o servidor vai recusar.
   */
  podeGerenciarUsuarios: boolean;
  /** `true` quando a plataforma suspendeu esta conta. */
  contaSuspensa: boolean;
  signOut: () => Promise<void>;
  /** Relê o perfil do banco — usado após o próprio usuário editar seus dados */
  recarregarPerfil: () => Promise<void>;
}

const AuthContext = createContext<AuthContextType | undefined>(undefined);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [session, setSession] = useState<Session | null>(null);
  const [perfil, setPerfil] = useState<UsuarioPerfil | null>(null);
  const [erroPerfil, setErroPerfil] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const versao = useRef(0);
  const ultimoPerfil = useRef<UsuarioPerfil | null>(null);

  const aplicarPerfil = useCallback((novo: UsuarioPerfil | null) => {
    const anterior = ultimoPerfil.current;
    if (anterior && (anterior.id !== novo?.id || anterior.status !== novo.status ||
        anterior.tipo !== novo.tipo || anterior.barbearia_id !== novo.barbearia_id)) {
      queryClient.clear();
    }
    ultimoPerfil.current = novo;
    setPerfil(novo);
    setErroPerfil(null);
  }, []);

  const lerPerfil = useCallback(async (id: string, emSegundoPlano = false) => {
    const leitura = ++versao.current;
    if (!emSegundoPlano) setLoading(true);
    try {
      const novo = await authService.obterPerfil(id);
      if (leitura === versao.current) aplicarPerfil(novo);
    } catch (erro) {
      if (leitura !== versao.current) return;
      aplicarPerfil(null);
      setErroPerfil(erro instanceof Error ? erro.message : 'Não foi possível carregar seu perfil.');
    } finally {
      if (leitura === versao.current) setLoading(false);
    }
  }, [aplicarPerfil]);

  useEffect(() => {
    let recebeuEvento = false;
    const invalidarLeituras = () => { versao.current += 1; };
    function sincronizar(atual: Session | null) {
      setSession(atual);
      setUser(atual?.user ?? null);
      if (atual) {
        void lerPerfil(atual.user.id, ultimoPerfil.current?.id === atual.user.id);
      } else {
        invalidarLeituras();
        aplicarPerfil(null);
        setLoading(false);
      }
    }

    const { data: { subscription } } = supabase.auth.onAuthStateChange((_evento, atual) => {
      recebeuEvento = true;
      sincronizar(atual);
    });
    void supabase.auth.getSession().then(({ data }) => {
      if (!recebeuEvento) sincronizar(data.session);
    });
    return () => {
      recebeuEvento = true;
      invalidarLeituras();
      subscription.unsubscribe();
    };
  }, [aplicarPerfil, lerPerfil]);

  // A suspensão e as mudanças de papel não renovam o JWT. O banco aplica
  // as regras imediatamente e a aba visível acompanha sem remontar o painel.
  useEffect(() => {
    if (!user || loading || erroPerfil) return;
    const atualizar = () => {
      if (!document.hidden) void lerPerfil(user.id, true);
    };
    const intervalo = window.setInterval(atualizar, 60_000);
    window.addEventListener('focus', atualizar);
    return () => {
      window.clearInterval(intervalo);
      window.removeEventListener('focus', atualizar);
    };
  }, [user, loading, erroPerfil, lerPerfil]);

  const signOut = async () => {
    // O chapéu (painel ou área do cliente) é da pessoa, não da aba: quem
    // entrar depois nesta mesma aba não deve herdar a escolha de quem saiu.
    esquecerAreaAtual();
    await supabase.auth.signOut();
  };

  const recarregarPerfil = async () => {
    if (user) await lerPerfil(user.id);
  };

  const contaSuspensa = perfil?.status === 'suspenso';
  const barbeariaId = contaSuspensa ? null : perfil?.barbearia_id ?? null;
  const tipo = perfil?.tipo ?? null;
  const podeGerenciarUsuarios = !contaSuspensa &&
    (tipo === 'admin_supremo' || (tipo === 'owner' && !!barbeariaId));

  const { podeOperar, motivoBloqueio } = useMemo(() => {
    if (!perfil) {
      return { podeOperar: false, motivoBloqueio: 'Seu perfil não foi carregado.' };
    }
    if (perfil.status === 'suspenso') {
      return {
        podeOperar: false,
        motivoBloqueio: 'Sua conta foi suspensa pela plataforma',
      };
    }
    if (perfil.tipo === 'admin_supremo') {
      return {
        podeOperar: false,
        motivoBloqueio: 'Administrador não opera dentro de uma barbearia específica',
      };
    }
    if (!perfil.barbearia_id) {
      return { podeOperar: false, motivoBloqueio: 'Sua conta não está vinculada a uma barbearia' };
    }
    return { podeOperar: true, motivoBloqueio: null };
  }, [perfil]);

  return (
    <AuthContext.Provider
      value={{
        user,
        session,
        perfil,
        barbeariaId,
        tipo,
        loading,
        erroPerfil,
        podeOperar,
        motivoBloqueio,
        podeGerenciarUsuarios,
        contaSuspensa,
        signOut,
        recarregarPerfil,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

export const useAuth = () => {
  const context = useContext(AuthContext);
  if (context === undefined) {
    throw new Error('useAuth must be used within an AuthProvider');
  }
  return context;
};
