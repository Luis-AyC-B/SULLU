import { ConflictException } from '@nestjs/common';
import { EstadoExamen, EstadoSolicitud, Prisma } from '@prisma/client';
import { UsuariosService } from '../usuarios/usuarios.service';
import { ExamenControladorService } from '../colaboradores/services/examen-controlador.service';
import { IngresosService } from '../ingresos/ingresos.service';
import { ExamenesService } from '../examenes/examenes.service';
import { ExamenEstudiantesService } from '../estudiantes/examen-estudiantes.service';
import { PrismaService } from '../prisma/prisma.service';
import { MailService } from '../mail/mail.service';
import { CargasEstudiantesService } from '../cargas-estudiantes/cargas-estudiantes.service';

function makeP2002(target: string[]) {
  return new Prisma.PrismaClientKnownRequestError('Unique constraint failed', {
    code: 'P2002',
    clientVersion: '6.19.3',
    meta: { target },
  });
}

describe('Control de duplicados en entidades principales', () => {
  it('UsuariosService.create rechaza correo duplicado sin importar mayúsculas ni espacios', async () => {
    const prisma = {
      usuario: {
        findFirst: jest.fn().mockResolvedValue({ id: 10 }),
      },
      $transaction: jest.fn(),
    } as unknown as PrismaService;
    const mail = {
      enviarCredenciales: jest.fn().mockResolvedValue(undefined),
    } as unknown as MailService;
    const service = new UsuariosService(prisma, mail);

    await expect(
      service.create({
        nombre: 'Ana',
        correo: '  ANA@exacontrol.com ',
        rolesIds: [2],
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('UsuariosService.create convierte error P2002 de concurrencia en ConflictException', async () => {
    const prisma = {
      usuario: {
        findFirst: jest.fn().mockResolvedValue(null),
      },
      $transaction: jest.fn().mockRejectedValue(makeP2002(['email'])),
    } as unknown as PrismaService;
    const mail = {
      enviarCredenciales: jest.fn().mockResolvedValue(undefined),
    } as unknown as MailService;
    const service = new UsuariosService(prisma, mail);

    await expect(
      service.create({
        nombre: 'Ana',
        correo: 'ana@exacontrol.com',
        rolesIds: [2],
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('ExamenControladorService.asignarControlador rechaza asignar el mismo colaborador dos veces al mismo examen', async () => {
    const createControlador = jest.fn();
    const prisma = {
      docenteColaborador: {
        findFirst: jest.fn().mockResolvedValueOnce(null).mockResolvedValueOnce({
          id: 1,
          colaboradorId: 5,
          estadoSolicitud: EstadoSolicitud.APROBADO,
        }),
      },
      examen: {
        findUnique: jest.fn().mockResolvedValue({
          id: 9,
          usuarioId: 3,
          estado: EstadoExamen.PROGRAMADO,
          reservaAmbiente: null,
        }),
      },
      examenControlador: {
        findMany: jest.fn().mockResolvedValue([
          {
            id: 77,
            examenId: 9,
            colaboradorId: 5,
            deletedAt: null,
            examen: { estado: EstadoExamen.PROGRAMADO, reservaAmbiente: null },
          },
        ]),
        create: createControlador,
      },
    } as unknown as PrismaService;

    const service = new ExamenControladorService(prisma);

    await expect(service.asignarControlador(9, 5, 3)).rejects.toThrow(
      ConflictException,
    );
    expect(createControlador).not.toHaveBeenCalled();
  });

  it('IngresosService.registrarIngresoManual convierte P2002 concurrente en ConflictException', async () => {
    const prisma = {
      examen: {
        findUnique: jest.fn().mockResolvedValue({
          id: 1,
          estado: EstadoExamen.EN_CURSO,
          reservaAmbiente: null,
        }),
      },
      usuario: {
        findUnique: jest.fn().mockResolvedValue({
          id: 2,
          roles: [{ rol: { nombre: 'Administrador' } }],
        }),
      },
      estudiante: {
        findFirst: jest.fn().mockResolvedValue({
          id: 5,
          cod_sis: '202401001',
          ci: '123456',
          nombre: 'Luis',
          apellido: 'Rojas',
        }),
      },
      examen_Estudiante: {
        findUnique: jest.fn().mockResolvedValue({
          estudianteId: 5,
          examenId: 1,
          estado_habilitado: true,
        }),
      },
      expulsion: { findFirst: jest.fn().mockResolvedValue(null) },
      ingreso: {
        findFirst: jest.fn().mockResolvedValue(null),
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest
          .fn()
          .mockRejectedValue(makeP2002(['estudiante_id', 'examen_id'])),
      },
      incidenciaIngreso: {
        create: jest.fn().mockResolvedValue({ id: 1 }),
      },
    } as unknown as PrismaService;

    const service = new IngresosService(prisma);

    await expect(
      service.registrarIngresoManual(
        { examenId: 1, identificador: '202401001', clienteSyncId: 'sync-1' },
        2,
      ),
    ).rejects.toThrow(ConflictException);
  });

  it('ExamenesService.create convierte P2002 de reserva duplicada en ConflictException', async () => {
    const prisma = {
      $transaction: jest
        .fn()
        .mockRejectedValue(makeP2002(['id_reservaAmbiente'])),
      reservaAmbiente: {
        findUnique: jest.fn().mockResolvedValue({
          id: 4,
          docenteId: 7,
          ambienteId: 2,
        }),
      },
      carrera_Materia: {
        findFirst: jest.fn().mockResolvedValue({ carreraId: 1 }),
      },
    } as unknown as PrismaService;

    const service = new ExamenesService(prisma);

    await expect(
      service.create(
        { materiaId: 1, tipoExamen: 'Parcial', reservaAmbienteId: 4 },
        7,
        true,
      ),
    ).rejects.toThrow(ConflictException);
  });

  it('ExamenEstudiantesService.registrarManual rechaza con ConflictException si el estudiante ya está vinculado al examen', async () => {
    const prisma = {
      examen: { findUnique: jest.fn().mockResolvedValue({ id: 3 }) },
    } as unknown as PrismaService;
    const cargas = {
      procesarEstudiantesParaExamen: jest.fn().mockResolvedValue({
        resumen: { estudiantes_reutilizados: 1 },
        rechazados: [],
        avisos: [],
        resultadosPorSis: new Map([
          [
            '202401001',
            { estudianteId: 5, estado_habilitado: true, ya_vinculado: true },
          ],
        ]),
      }),
    } as unknown as CargasEstudiantesService;

    const service = new ExamenEstudiantesService(prisma, cargas);

    await expect(
      service.registrarManual(3, {
        nombre: 'Ana',
        apellido: 'Torres',
        cod_sis: '202401001',
      }),
    ).rejects.toThrow(ConflictException);
  });
});
