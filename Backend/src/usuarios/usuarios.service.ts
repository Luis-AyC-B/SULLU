/* eslint-disable */
import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { CreateUsuarioDto } from './dto/create-usuario.dto';
import { UpdateUsuarioDto } from './dto/update-usuario.dto';
import { UpdatePasswordDto } from './dto/update-password.dto';
import { UpdateAlcanceDto } from './dto/update-alcance.dto';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { ADMIN_CENTRAL_ID, ROL_ADMINISTRADOR_ID } from './usuarios.constants';

import { MailService } from '../mail/mail.service';

type AlcanceInput = {
  facultadId: number;
  carreraId?: number | null;
  materiaId?: number | null;
};

@Injectable()
export class UsuariosService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly mailService: MailService,
  ) {}

  /**
   * Normaliza los alcances recibidos:
   * - carreraId / materiaId en 0, undefined o null => null
   *   (sin carrera = toda la facultad; sin materia = toda la carrera)
   * - una materia requiere carrera
   * - elimina alcances duplicados
   */
  private normalizarAlcances(alcances: AlcanceInput[] = []) {
    const vistos = new Set<string>();
    const result: {
      facultadId: number;
      carreraId: number | null;
      materiaId: number | null;
    }[] = [];

    for (const a of alcances) {
      const facultadId = Number(a.facultadId);
      const carreraId = Number(a.carreraId) || null;
      const materiaId = Number(a.materiaId) || null;

      if (!facultadId) {
        throw new BadRequestException('Cada alcance requiere una facultad');
      }
      if (materiaId && !carreraId) {
        throw new BadRequestException(
          'Para asignar una materia debes indicar la carrera',
        );
      }

      const key = `${facultadId}-${carreraId}-${materiaId}`;
      if (vistos.has(key)) continue;
      vistos.add(key);
      result.push({ facultadId, carreraId, materiaId });
    }

    return result;
  }

  async getCatalogosAcademicos() {
    const [facultades, carreras, materias] = await Promise.all([
      this.prisma.facultad.findMany({ orderBy: { nombre: 'asc' } }),
      this.prisma.carrera.findMany({ orderBy: { nombre: 'asc' } }),
      this.prisma.materia.findMany({
        orderBy: { nombre: 'asc' },
        include: { carreras: { select: { carreraId: true } } },
      }),
    ]);

    return {
      facultades,
      carreras,
      materias: materias.map(({ carreras: rel, ...m }) => ({
        ...m,
        carreraIds: rel.map((c) => c.carreraId),
      })),
    };
  }

  async create(dto: CreateUsuarioDto) {
  this.asegurarSinRolAdministrador(dto.rolesIds);

  const correoLimpio = dto.correo.trim().toLowerCase();
  const rolesUnicos = Array.from(new Set((dto.rolesIds ?? []).map(Number)));

  const existe = await this.prisma.usuario.findFirst({
    where: {
      correo: { equals: correoLimpio, mode: 'insensitive' },
    },
  });
  if (existe) {
    throw new ConflictException('Ya existe un usuario con este correo');
  }

  const alcances = this.normalizarAlcances(dto.alcances);

  const rawPassword = dto.password || Math.random().toString(36).slice(-8);
  const passwordHash = await bcrypt.hash(rawPassword, 10);

  let result: { usuario: any; reactivado: boolean };
  try {
    result = await this.prisma.$transaction(async (tx) => {
      const usuario = await tx.usuario.create({
        data: {
          nombre: dto.nombre.trim(),
          apellido: dto.apellido?.trim(),
          correo: correoLimpio,
          telefono: dto.telefono?.trim(),
          password: passwordHash,
        },
      });

      if (rolesUnicos.length > 0) {
        await tx.usuario_Rol.createMany({
          data: rolesUnicos.map((rolId) => ({
            usuarioId: usuario.id,
            rolId,
          })),
          skipDuplicates: true,
        });
      }

      if (alcances.length > 0) {
        await tx.usuario_Alcance.createMany({
          data: alcances.map((a) => ({
            usuarioId: usuario.id,
            ...a,
          })),
        });
      }

      return { usuario, reactivado: false };
    });
  } catch (error) {
    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === 'P2002'
    ) {
      throw new ConflictException('Ya existe un usuario con este correo');
    }
    throw error;
  }

  // Enviar correo sin bloquear la respuesta si falla
  this.mailService.enviarCredenciales(correoLimpio, rawPassword, dto.nombre).catch(() => {});

  return result;
}

  async findAll(
  page = 1,
  limit = 10,
  search?: string,
  rolId?: number,
  incluirInactivos = false,
) {
  const skip = (page - 1) * limit;

  const where: any = incluirInactivos ? {} : { deletedAt: null };
  if (search) {
    where.OR = [
      { nombre: { contains: search, mode: 'insensitive' } },
      { apellido: { contains: search, mode: 'insensitive' } },
      { correo: { contains: search, mode: 'insensitive' } },
    ];
  }
  if (rolId) {
    where.roles = { some: { rolId: Number(rolId) } };
  }

  const [total, data] = await Promise.all([
    this.prisma.usuario.count({ where }),
    this.prisma.usuario.findMany({
      where,
      skip,
      take: Number(limit),
      orderBy: { deletedAt: 'asc' }, // activos primero, inactivos al final
      include: {
        roles: { include: { rol: true } },
        alcances: { include: { facultad: true, carrera: true, materia: true } },
      },
    }),
  ]);

  return { total, page: Number(page), limit: Number(limit), data };
}

  async findOne(id: number) {
    const usuario = await this.prisma.usuario.findUnique({
      where: { id },
      include: {
        roles: { include: { rol: true } },
        alcances: { include: { facultad: true, carrera: true, materia: true } },
      },
    });

    if (!usuario || usuario.deletedAt !== null) {
      throw new NotFoundException('Usuario no encontrado');
    }
    return usuario;
  }

  async update(id: number, dto: UpdateUsuarioDto) {
  this.asegurarNoEsAdminCentral(id);
  this.asegurarSinRolAdministrador(dto.rolesIds);

  const existe = await this.prisma.usuario.findUnique({ where: { id } });
  if (!existe || existe.deletedAt !== null) {
    throw new NotFoundException('Usuario no encontrado');
  }

  const { rolesIds, ...dataToUpdate } = dto;
  const rolesUnicos = rolesIds ? Array.from(new Set(rolesIds.map(Number))) : undefined;

  try {
    return await this.prisma.$transaction(async (tx) => {
      if (rolesUnicos) {
        await tx.usuario_Rol.deleteMany({ where: { usuarioId: id } });
        if (rolesUnicos.length > 0) {
          await tx.usuario_Rol.createMany({
            data: rolesUnicos.map((rolId) => ({
              usuarioId: id,
              rolId,
            })),
            skipDuplicates: true,
          });
        }
      }

      return tx.usuario.update({
        where: { id },
        data: dataToUpdate,
      });
    });
  } catch (error) {
    if (
      error instanceof Prisma.PrismaClientKnownRequestError &&
      error.code === 'P2002'
    ) {
      throw new ConflictException('Ya existe un usuario con estos datos');
    }
    throw error;
  }
}

  async updatePassword(id: number, dto: UpdatePasswordDto) {
    this.asegurarNoEsAdminCentral(id);
    const existe = await this.prisma.usuario.findUnique({ where: { id } });
    if (!existe || existe.deletedAt !== null) {
      throw new NotFoundException('Usuario no encontrado');
    }

    const passwordHash = await bcrypt.hash(dto.password, 10);
    await this.prisma.usuario.update({
      where: { id },
      data: { password: passwordHash },
    });

    return { message: 'Contraseña actualizada exitosamente' };
  }
private asegurarNoEsAdminCentral(id: number) {
  if (id === ADMIN_CENTRAL_ID) {
    throw new ForbiddenException(
      'El administrador central del sistema no se puede modificar ni deshabilitar',
    );
  }
}

private asegurarSinRolAdministrador(rolesIds?: (number | string)[]) {
  if (rolesIds?.some((rolId) => Number(rolId) === ROL_ADMINISTRADOR_ID)) {
    throw new BadRequestException(
      'El rol Administrador está reservado al administrador central del sistema',
    );
  }
}

  async remove(id: number) {
  this.asegurarNoEsAdminCentral(id);

  const existe = await this.prisma.usuario.findUnique({
    where: { id },
  });

  if (!existe || existe.deletedAt !== null) {
    throw new NotFoundException('Usuario no encontrado');
  }

  // Soft delete: solo marca la baja, no elimina el registro ni sus relaciones
  return this.prisma.usuario.update({
    where: { id },
    data: { deletedAt: new Date() },
  });
}

async reactivar(id: number) {
  const existe = await this.prisma.usuario.findUnique({ where: { id } });

  if (!existe) {
    throw new NotFoundException('Usuario no encontrado');
  }
  if (existe.deletedAt === null) {
    throw new BadRequestException('El usuario ya está activo');
  }

  return this.prisma.usuario.update({
    where: { id },
    data: { deletedAt: null },
  });
}

  async updateAlcance(id: number, dto: UpdateAlcanceDto) {
     this.asegurarNoEsAdminCentral(id);
    const existe = await this.prisma.usuario.findUnique({ where: { id } });
    if (!existe || existe.deletedAt !== null) {
      throw new NotFoundException('Usuario no encontrado');
    }

    // Se valida antes de la transacción: si falla, no se borran los alcances anteriores
    const alcances = this.normalizarAlcances(dto.alcances);

    return this.prisma.$transaction(async (tx) => {
      // Eliminar los alcances anteriores
      await tx.usuario_Alcance.deleteMany({
        where: { usuarioId: id },
      });

      // Crear los nuevos
      if (alcances.length > 0) {
        await tx.usuario_Alcance.createMany({
          data: alcances.map((a) => ({
            usuarioId: id,
            ...a,
          })),
        });
      }

      return { message: 'Alcances actualizados correctamente' };
    });
  }
}