import { useState } from 'react';
import { useLocation, useNavigate, Link } from 'react-router-dom';
import { supabase } from '@/lib/supabase';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { AuthLayout } from '@/components/auth/AuthLayout';
import { AlertaDeErro } from '@/components/auth/AlertaDeErro';
import { CampoDeSenha } from '@/components/auth/CampoDeSenha';
import { authService } from '@/services/auth.service';
import { PAPEIS_POR_AREA, rotaInicialDoPapel } from '@/lib/auth/areas';
import { lerRetomadaDeReserva } from '@/lib/agendamento-retomada';

export default function Login() {
  const navigate = useNavigate();
  const { state } = useLocation();
  const reserva = lerRetomadaDeReserva(state);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');

    const { data, error } = await supabase.auth.signInWithPassword({
      email,
      password,
    });

    if (error) {
      setError(error.message);
      setLoading(false);
      return;
    }

    // O destino depende do papel. Antes era `/dashboard` fixo, o que mandava
    // todo mundo para o painel de gestão — e o cliente batia na barreira do
    // ProtectedRoute. Ler o perfil aqui evita o desvio visível: a pessoa vai
    // direto para a área dela.
    //
    // O ProtectedRoute continua sendo quem decide de verdade; isto é só para
    // escolher a primeira porta. Se a leitura falhar, manda para a gestão e
    // deixa o ProtectedRoute tratar — ele tem a tela de erro com "tentar de
    // novo", que é melhor do que travar o login.
    try {
      const perfil = data.user ? await authService.obterPerfil(data.user.id) : null;
      if (reserva && perfil && PAPEIS_POR_AREA.cliente.includes(perfil.tipo)) {
        navigate(`/b/${reserva.slug}/agendar`, { replace: true, state: { reserva } });
        return;
      }
      // Quem so e cliente vai direto: perguntar 'como voce quer entrar?' para
      // quem so tem uma porta e atrito puro. Quem trabalha numa barbearia
      // escolhe, porque tem duas vidas no produto.
      const trabalhaNumaBarbearia =
        perfil?.tipo === 'owner' || perfil?.tipo === 'gerente' || perfil?.tipo === 'profissional';
      navigate(
        trabalhaNumaBarbearia
          ? '/escolher-acesso'
          : (rotaInicialDoPapel(perfil?.tipo) ?? '/dashboard')
      );
    } catch {
      navigate('/dashboard');
    }
  };

  return (
    <AuthLayout
      titulo="Entrar"
      descricao={reserva ? 'Entre para continuar sua reserva.' : 'Acesse o painel da sua barbearia.'}
      rodape={
        <>
          Não tem uma conta?{' '}
          <Link to="/cadastro" className="font-medium text-primary-readable underline underline-offset-4">
            Cadastre-se
          </Link>
        </>
      }
    >
      <form onSubmit={handleLogin} className="space-y-4">
        <AlertaDeErro mensagem={error} />

        <div className="space-y-2">
          <Label htmlFor="email">E-mail</Label>
          <Input
            id="email"
            type="email"
            placeholder="m@exemplo.com"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
          />
        </div>

        <CampoDeSenha id="password" valor={password} aoMudar={setPassword} />

        <Button className="w-full" type="submit" disabled={loading}>
          {loading ? 'Entrando...' : 'Entrar'}
        </Button>
      </form>
    </AuthLayout>
  );
}
