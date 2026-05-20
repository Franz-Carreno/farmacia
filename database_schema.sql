-- ============================================================================
-- SISTEMA DE GESTIÓN DE FARMACIAS "ECOFARM"
-- SCRIPT DE BASE DE DATOS - SQL SERVER (T-SQL)
-- ============================================================================
-- Autor: Desarrollador Full-Stack & Arquitecto de Base de Datos
-- Propósito: Definición del esquema relacional, restricciones de integridad
--            y optimización de consultas críticas (FEFO, Alertas, Kardex).
-- ============================================================================

-- 1. CREACIÓN DE LA BASE DE DATOS (SI NO EXISTE)
IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'ECOFARM')
BEGIN
    CREATE DATABASE ECOFARM;
END
GO

USE ECOFARM;
GO

-- ============================================================================
-- LIMPIEZA DE TABLAS PREVIAS (Para ejecuciones repetidas seguras)
-- ============================================================================
IF OBJECT_ID('dbo.Alergias_Pacientes', 'U') IS NOT NULL DROP TABLE dbo.Alergias_Pacientes;
IF OBJECT_ID('dbo.Interacciones_Medicamentosas', 'U') IS NOT NULL DROP TABLE dbo.Interacciones_Medicamentosas;
IF OBJECT_ID('dbo.Kardex', 'U') IS NOT NULL DROP TABLE dbo.Kardex;
IF OBJECT_ID('dbo.Recetas_Controladas', 'U') IS NOT NULL DROP TABLE dbo.Recetas_Controladas;
IF OBJECT_ID('dbo.Detalle_Ventas', 'U') IS NOT NULL DROP TABLE dbo.Detalle_Ventas;
IF OBJECT_ID('dbo.Ventas', 'U') IS NOT NULL DROP TABLE dbo.Ventas;
IF OBJECT_ID('dbo.Lotes_Vencimientos', 'U') IS NOT NULL DROP TABLE dbo.Lotes_Vencimientos;
IF OBJECT_ID('dbo.Productos', 'U') IS NOT NULL DROP TABLE dbo.Productos;
IF OBJECT_ID('dbo.Laboratorios', 'U') IS NOT NULL DROP TABLE dbo.Laboratorios;
IF OBJECT_ID('dbo.Categorias', 'U') IS NOT NULL DROP TABLE dbo.Categorias;
IF OBJECT_ID('dbo.Pacientes', 'U') IS NOT NULL DROP TABLE dbo.Pacientes;
IF OBJECT_ID('dbo.Usuarios', 'U') IS NOT NULL DROP TABLE dbo.Usuarios;
GO

-- ============================================================================
-- 2. TABLAS MAESTRAS Y DE CONTROL DE USUARIOS
-- ============================================================================

-- TABLA: Usuarios
-- Almacena los credenciales hasheados y los roles del personal.
CREATE TABLE Usuarios (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL,
    Username NVARCHAR(50) NOT NULL CONSTRAINT UQ_Usuarios_Username UNIQUE,
    PasswordHash NVARCHAR(255) NOT NULL, -- Hashed con bcrypt/Argon2
    Rol NVARCHAR(30) NOT NULL CONSTRAINT CHK_Usuarios_Rol CHECK (Rol IN ('ADMINISTRADOR', 'QUIMICO_FARMACEUTICO', 'CAJERO')),
    Activo BIT NOT NULL CONSTRAINT DF_Usuarios_Activo DEFAULT (1),
    FechaCreacion DATETIME2(3) NOT NULL CONSTRAINT DF_Usuarios_Fecha DEFAULT (GETDATE())
);
GO

-- TABLA: Pacientes (Módulo CRM)
-- Almacena datos del paciente y puntos de fidelidad.
CREATE TABLE Pacientes (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(150) NOT NULL,
    TipoDocumento NVARCHAR(20) NOT NULL CONSTRAINT CHK_Pacientes_TipoDocumento CHECK (TipoDocumento IN ('DNI', 'RUC', 'PASAPORTE', 'CE')),
    NumeroDocumento NVARCHAR(20) NOT NULL CONSTRAINT UQ_Pacientes_Doc UNIQUE,
    Telefono NVARCHAR(20) NULL,
    Email NVARCHAR(100) NULL,
    FechaNacimiento DATE NULL,
    PuntosAcumulados INT NOT NULL CONSTRAINT DF_Pacientes_Puntos DEFAULT (0) CONSTRAINT CHK_Pacientes_Puntos CHECK (PuntosAcumulados >= 0),
    FechaRegistro DATETIME2(3) NOT NULL CONSTRAINT DF_Pacientes_Fecha DEFAULT (GETDATE())
);
GO

-- TABLA: Categorias
CREATE TABLE Categorias (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(50) NOT NULL CONSTRAINT UQ_Categorias_Nombre UNIQUE,
    Descripcion NVARCHAR(250) NULL,
    Activo BIT NOT NULL CONSTRAINT DF_Categorias_Activo DEFAULT (1)
);
GO

-- TABLA: Laboratorios
CREATE TABLE Laboratorios (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(100) NOT NULL CONSTRAINT UQ_Laboratorios_Nombre UNIQUE,
    Contacto NVARCHAR(100) NULL,
    Telefono NVARCHAR(20) NULL,
    Activo BIT NOT NULL CONSTRAINT DF_Laboratorios_Activo DEFAULT (1)
);
GO

-- ============================================================================
-- 3. MÓDULO DE INVENTARIO Y CATALOGO DE PRODUCTOS
-- ============================================================================

-- TABLA: Productos
-- Representa la ficha técnica y la regla de fraccionamiento.
-- DISEÑO CLAVE: El stock siempre se calcula internamente en la unidad más pequeña 
-- para evitar errores de coma flotante y asegurar la consistencia.
CREATE TABLE Productos (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    Nombre NVARCHAR(150) NOT NULL,
    CodigoBarras NVARCHAR(50) NULL CONSTRAINT UQ_Productos_Codigo UNIQUE,
    PrincipioActivo NVARCHAR(150) NULL,
    AccionTerapeutica NVARCHAR(150) NULL,
    CategoriaId INT NOT NULL CONSTRAINT FK_Productos_Categorias REFERENCES Categorias(Id),
    LaboratorioId INT NOT NULL CONSTRAINT FK_Productos_Laboratorios REFERENCES Laboratorios(Id),
    Presentacion NVARCHAR(50) NOT NULL, -- Ej: 'Caja', 'Blister', 'Jarabe', 'Ampolla'
    
    -- Soporte para Unidades y Fracciones
    UnidadesPorCaja INT NOT NULL CONSTRAINT DF_Productos_Unidades DEFAULT (1) CONSTRAINT CHK_Productos_Unidades CHECK (UnidadesPorCaja >= 1),
    
    -- Precios de Venta
    PrecioVentaCaja DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Productos_PrecioCaja CHECK (PrecioVentaCaja >= 0),
    PrecioVentaFraccion DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Productos_PrecioFrac CHECK (PrecioVentaFraccion >= 0),
    
    -- Parámetros de Stock (en unidades físicas mínimas/fracciones)
    StockMinimo INT NOT NULL CONSTRAINT DF_Productos_Min DEFAULT (0) CONSTRAINT CHK_Productos_Min CHECK (StockMinimo >= 0),
    StockMaximo INT NOT NULL CONSTRAINT DF_Productos_Max DEFAULT (0) CONSTRAINT CHK_Productos_Max CHECK (StockMaximo >= 0),
    
    -- Regulaciones Sanitarias
    RequiereReceta BIT NOT NULL CONSTRAINT DF_Productos_Receta DEFAULT (0),
    EsControlado BIT NOT NULL CONSTRAINT DF_Productos_Controlado DEFAULT (0), -- Psicotrópicos y Estupefacientes
    
    Activo BIT NOT NULL CONSTRAINT DF_Productos_Activo DEFAULT (1),
    FechaCreacion DATETIME2(3) NOT NULL CONSTRAINT DF_Productos_Fecha DEFAULT (GETDATE())
);
GO

-- TABLA: Lotes_Vencimientos (Algoritmo FEFO)
-- Controla los lotes físicos y sus respectivas fechas de vencimiento.
-- PROTECCIÓN: Restricciones CHECK garantizan que no exista stock negativo ni sobre-reservación.
CREATE TABLE Lotes_Vencimientos (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    ProductoId INT NOT NULL CONSTRAINT FK_Lotes_Productos REFERENCES Productos(Id),
    CodigoLote NVARCHAR(50) NOT NULL,
    FechaVencimiento DATE NOT NULL,
    
    -- Stock expresado en la UNIDAD MÍNIMA (ej: tabletas individuales)
    StockFisico INT NOT NULL CONSTRAINT CHK_Lotes_StockFisico CHECK (StockFisico >= 0),
    StockReservado INT NOT NULL CONSTRAINT DF_Lotes_StockReservado DEFAULT (0) CONSTRAINT CHK_Lotes_StockReservado CHECK (StockReservado >= 0),
    
    FechaIngreso DATETIME2(3) NOT NULL CONSTRAINT DF_Lotes_FechaIngreso DEFAULT (GETDATE()),
    
    -- Regla de Integridad: El stock reservado (por ventas en curso) no puede superar al físico.
    CONSTRAINT CHK_Lotes_ReservaCoherente CHECK (StockFisico >= StockReservado),
    -- Clave Única para evitar duplicar el mismo lote en el mismo producto.
    CONSTRAINT UQ_Lote_Producto UNIQUE (ProductoId, CodigoLote)
);
GO

-- ============================================================================
-- 4. MÓDULO DE VENTAS (POS)
-- ============================================================================

-- TABLA: Ventas
-- Registra la cabecera de la transacción de venta y datos de facturación electrónica.
CREATE TABLE Ventas (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    TipoComprobante NVARCHAR(20) NOT NULL CONSTRAINT CHK_Ventas_Comprobante CHECK (TipoComprobante IN ('BOLETA', 'FACTURA', 'TICKET')),
    SerieComprobante NVARCHAR(10) NOT NULL, -- Ej: 'B001', 'F001'
    NumeroComprobante NVARCHAR(20) NOT NULL, -- Correlativo incremental diario o mensual
    FechaVenta DATETIME2(3) NOT NULL CONSTRAINT DF_Ventas_Fecha DEFAULT (GETDATE()),
    
    UsuarioId INT NOT NULL CONSTRAINT FK_Ventas_Usuarios REFERENCES Usuarios(Id),
    PacienteId INT NULL CONSTRAINT FK_Ventas_Pacientes REFERENCES Pacientes(Id),
    
    MetodoPago NVARCHAR(30) NOT NULL CONSTRAINT CHK_Ventas_Metodo CHECK (MetodoPago IN ('EFECTIVO', 'TARJETA', 'TRANSFERENCIA', 'MIXTO', 'CREDITO')),
    
    -- Valores monetarios
    Subtotal DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Ventas_Subtotal CHECK (Subtotal >= 0),
    Descuento DECIMAL(12, 2) NOT NULL CONSTRAINT DF_Ventas_Descuento DEFAULT (0) CONSTRAINT CHK_Ventas_Descuento CHECK (Descuento >= 0),
    Impuesto DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Ventas_Impuesto CHECK (Impuesto >= 0),
    Total DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Ventas_Total CHECK (Total >= 0),
    
    Estado NVARCHAR(20) NOT NULL CONSTRAINT DF_Ventas_Estado DEFAULT ('COMPLETADA') CONSTRAINT CHK_Ventas_Estado CHECK (Estado IN ('COMPLETADA', 'ANULADA')),
    
    -- Campos SUNAT / Entidades de Facturación Electrónica
    EstadoSunat NVARCHAR(30) NULL CONSTRAINT CHK_Ventas_Sunat CHECK (EstadoSunat IN ('ACEPTADO', 'RECHAZADO', 'PENDIENTE')),
    HashFirma NVARCHAR(255) NULL, -- Hash XML firmado digitalmente
    
    CONSTRAINT UQ_Ventas_Comprobante UNIQUE (TipoComprobante, SerieComprobante, NumeroComprobante)
);
GO

-- TABLA: Detalle_Ventas
-- Detalle de los ítems de venta vinculados a un lote específico para trazabilidad.
CREATE TABLE Detalle_Ventas (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    VentaId INT NOT NULL CONSTRAINT FK_DetalleVentas_Ventas REFERENCES Ventas(Id),
    ProductoId INT NOT NULL CONSTRAINT FK_DetalleVentas_Productos REFERENCES Productos(Id),
    LoteId INT NOT NULL CONSTRAINT FK_DetalleVentas_Lotes REFERENCES Lotes_Vencimientos(Id),
    
    -- Registro informativo en unidades legibles
    CantidadCajas INT NOT NULL CONSTRAINT DF_Detalle_Cajas DEFAULT (0) CONSTRAINT CHK_Detalle_Cajas CHECK (CantidadCajas >= 0),
    CantidadFracciones INT NOT NULL CONSTRAINT DF_Detalle_Fracciones DEFAULT (0) CONSTRAINT CHK_Detalle_Fracciones CHECK (CantidadFracciones >= 0),
    
    -- Cantidad total descontada (en unidades mínimas). Fórmula: (Cajas * UnidadesPorCaja) + Fracciones
    CantidadTotalUnidades INT NOT NULL CONSTRAINT CHK_Detalle_CantTotal CHECK (CantidadTotalUnidades > 0),
    
    PrecioUnitarioAplicado DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Detalle_PrecioUnit CHECK (PrecioUnitarioAplicado >= 0),
    Subtotal DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Detalle_Subtotal CHECK (Subtotal >= 0),
    DescuentoAplicado DECIMAL(12, 2) NOT NULL CONSTRAINT DF_Detalle_Desc DEFAULT (0) CONSTRAINT CHK_Detalle_Desc CHECK (DescuentoAplicado >= 0),
    Total DECIMAL(12, 2) NOT NULL CONSTRAINT CHK_Detalle_Total CHECK (Total >= 0)
);
GO

-- TABLA: Recetas_Controladas
-- Registro de auditoría obligatorio por el Ministerio de Salud para fármacos controlados.
CREATE TABLE Recetas_Controladas (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    VentaId INT NOT NULL CONSTRAINT UQ_Recetas_Venta UNIQUE CONSTRAINT FK_Recetas_Ventas REFERENCES Ventas(Id),
    
    MedicoNombre NVARCHAR(150) NOT NULL,
    MedicoColegiatura NVARCHAR(30) NOT NULL, -- Ej: CMP (Perú), Cédula Prof. (México)
    PacienteNombre NVARCHAR(150) NOT NULL,
    PacienteDocumento NVARCHAR(20) NOT NULL,
    FechaEmision DATE NOT NULL,
    RecetaRetenida BIT NOT NULL CONSTRAINT DF_Recetas_Retenida DEFAULT (1),
    ArchivoRecetaUrl NVARCHAR(500) NULL, -- Ubicación del PDF o imagen escaneada
    FechaRegistro DATETIME2(3) NOT NULL CONSTRAINT DF_Recetas_FechaReg DEFAULT (GETDATE())
);
GO

-- ============================================================================
-- 5. HISTORIAL DE MOVIMIENTOS E HISTÓRICO (AUDITORÍA)
-- ============================================================================

-- TABLA: Kardex
-- Libro de control diario de stock. Registro inalterable de todos los movimientos de inventario.
CREATE TABLE Kardex (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    ProductoId INT NOT NULL CONSTRAINT FK_Kardex_Productos REFERENCES Productos(Id),
    LoteId INT NULL CONSTRAINT FK_Kardex_Lotes REFERENCES Lotes_Vencimientos(Id),
    
    TipoMovimiento NVARCHAR(30) NOT NULL CONSTRAINT CHK_Kardex_Tipo CHECK (
        TipoMovimiento IN (
            'ENTRADA_COMPRA', 'SALIDA_VENTA', 'SALIDA_ANULACION_VENTA',
            'ENTRADA_ANULACION_VENTA', 'AJUSTE_SOBRANTE', 'AJUSTE_FALTANTE',
            'DEVOLUCION_PROVEEDOR', 'TRANSFERENCIA_ENTRADA', 'TRANSFERENCIA_SALIDA'
        )
    ),
    
    -- Expresado en unidades mínimas (positivo para incrementos, negativo para decrementos)
    Cantidad INT NOT NULL CONSTRAINT CHK_Kardex_Cantidad CHECK (Cantidad <> 0),
    
    StockAnterior INT NOT NULL CONSTRAINT CHK_Kardex_StockAnt CHECK (StockAnterior >= 0),
    StockNuevo INT NOT NULL CONSTRAINT CHK_Kardex_StockNue CHECK (StockNuevo >= 0),
    
    CostoUnitario DECIMAL(12, 4) NOT NULL CONSTRAINT CHK_Kardex_Costo CHECK (CostoUnitario >= 0),
    
    UsuarioId INT NOT NULL CONSTRAINT FK_Kardex_Usuarios REFERENCES Usuarios(Id),
    FechaMovimiento DATETIME2(3) NOT NULL CONSTRAINT DF_Kardex_Fecha DEFAULT (GETDATE()),
    
    Justificacion NVARCHAR(250) NULL,
    
    -- Integridad: Si el tipo es un ajuste (sobrante/faltante), la justificación DEBE llenarse.
    CONSTRAINT CHK_Kardex_AjusteJustificado CHECK (
        TipoMovimiento NOT IN ('AJUSTE_SOBRANTE', 'AJUSTE_FALTANTE') OR 
        (Justificacion IS NOT NULL AND LEN(LTRIM(RTRIM(Justificacion))) > 0)
    )
);
GO

-- ============================================================================
-- 6. MÓDULO DE SEGURIDAD CLÍNICA (ALERTAS E INTERACCIONES)
-- ============================================================================

-- TABLA: Interacciones_Medicamentosas
-- Contiene las contraindicaciones cruzadas entre principios activos.
CREATE TABLE Interacciones_Medicamentosas (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    PrincipioActivoA NVARCHAR(150) NOT NULL,
    PrincipioActivoB NVARCHAR(150) NOT NULL,
    Gravedad NVARCHAR(20) NOT NULL CONSTRAINT CHK_Interacciones_Gravedad CHECK (Gravedad IN ('LEVE', 'MODERADA', 'GRAVE')),
    Descripcion NVARCHAR(500) NOT NULL,
    
    -- Previene duplicar la interacción en el mismo sentido
    CONSTRAINT UQ_Interaccion_Principios UNIQUE (PrincipioActivoA, PrincipioActivoB)
);
GO

-- TABLA: Alergias_Pacientes
-- Relación de alergias del paciente con principios activos.
CREATE TABLE Alergias_Pacientes (
    Id INT IDENTITY(1,1) PRIMARY KEY,
    PacienteId INT NOT NULL CONSTRAINT FK_AlergiasPacientes_Pacientes REFERENCES Pacientes(Id) ON DELETE CASCADE,
    PrincipioActivo NVARCHAR(150) NOT NULL,
    Notas NVARCHAR(250) NULL,
    
    CONSTRAINT UQ_Paciente_Alergia UNIQUE (PacienteId, PrincipioActivo)
);
GO

-- ============================================================================
-- 7. CREACIÓN DE ÍNDICES OPTIMIZADOS PARA RENDIMIENTO
-- ============================================================================

-- ÍNDICE 1: Búsqueda rápida de productos por Código de Barras (POS)
CREATE UNIQUE NONCLUSTERED INDEX IX_Productos_CodigoBarras 
ON Productos(CodigoBarras) 
WHERE CodigoBarras IS NOT NULL;
GO

-- ÍNDICE 2: Búsqueda y filtrado de productos por Principio Activo o Nombre (POS/Sugerencias)
CREATE NONCLUSTERED INDEX IX_Productos_PrincipioNombre 
ON Productos(PrincipioActivo, Nombre)
INCLUDE (UnidadesPorCaja, PrecioVentaCaja, PrecioVentaFraccion);
GO

-- ÍNDICE 3: Algoritmo FEFO para selección de lotes con stock físico disponible
-- Optimiza el SELECT del POS al buscar lotes ordenados por vencimiento de un producto específico.
CREATE NONCLUSTERED INDEX IX_Lotes_FEFO 
ON Lotes_Vencimientos(ProductoId, FechaVencimiento ASC)
INCLUDE (StockFisico, StockReservado, CodigoLote);
GO

-- ÍNDICE 4: Alertas de Vencimiento de lotes
-- Optimiza los reportes y alertas del sistema de lotes por vencer.
CREATE NONCLUSTERED INDEX IX_Lotes_Vencimiento 
ON Lotes_Vencimientos(FechaVencimiento)
INCLUDE (ProductoId, StockFisico, CodigoLote);
GO

-- ÍNDICE 5: Auditoría y trazabilidad en Kardex
-- Optimiza la visualización de la tarjeta de control por producto.
CREATE NONCLUSTERED INDEX IX_Kardex_ProductoFecha
ON Kardex(ProductoId, FechaMovimiento DESC)
INCLUDE (TipoMovimiento, Cantidad, StockNuevo);
GO

-- ÍNDICE 6: Búsqueda de Ventas por Paciente
CREATE NONCLUSTERED INDEX IX_Ventas_Paciente 
ON Ventas(PacienteId, FechaVenta DESC);
GO

-- ============================================================================
-- 8. DATOS SEMILLA (SEED DATA) PARA PRUEBAS Y VALIDACIÓN
-- ============================================================================

-- Insertar Categorías
INSERT INTO Categorias (Nombre, Descripcion) VALUES 
('Analgesicos', 'Medicamentos para aliviar el dolor físico.'),
('Antibioticos', 'Medicamentos para combatir infecciones bacterianas.'),
('Psicotropicos', 'Medicamentos controlados que actúan sobre el sistema nervioso central.');

-- Insertar Laboratorios
INSERT INTO Laboratorios (Nombre, Contacto, Telefono) VALUES 
('ROCHE FARMA', 'Juan Perez', '999888777'),
('PFIZER S.A.', 'Ana Gomez', '999111222'),
('PORTUGAL S.R.L.', 'Carlos Ruiz', '955444333');

-- Insertar Productos
-- Producto A: Analgésico común
INSERT INTO Productos (Nombre, CodigoBarras, PrincipioActivo, AccionTerapeutica, CategoriaId, LaboratorioId, Presentacion, UnidadesPorCaja, PrecioVentaCaja, PrecioVentaFraccion, StockMinimo, StockMaximo, RequiereReceta, EsControlado)
VALUES 
('Paracetamol 500mg', '7750123456789', 'Paracetamol', 'Analgesico y Antipiretico', 1, 3, 'Caja', 100, 20.00, 0.25, 200, 2000, 0, 0);

-- Producto B: Antibiótico (requiere receta)
INSERT INTO Productos (Nombre, CodigoBarras, PrincipioActivo, AccionTerapeutica, CategoriaId, LaboratorioId, Presentacion, UnidadesPorCaja, PrecioVentaCaja, PrecioVentaFraccion, StockMinimo, StockMaximo, RequiereReceta, EsControlado)
VALUES 
('Amoxicilina 500mg', '7750987654321', 'Amoxicilina', 'Antibiotico de amplio espectro', 2, 2, 'Caja', 30, 15.00, 0.60, 90, 900, 1, 0);

-- Producto C: Psicotrópico Controlado (requiere receta y es controlado)
INSERT INTO Productos (Nombre, CodigoBarras, PrincipioActivo, AccionTerapeutica, CategoriaId, LaboratorioId, Presentacion, UnidadesPorCaja, PrecioVentaCaja, PrecioVentaFraccion, StockMinimo, StockMaximo, RequiereReceta, EsControlado)
VALUES 
('Clonazepam 2mg', '7751112223334', 'Clonazepam', 'Anxiolitico y Anticonvulsivante', 3, 1, 'Caja', 30, 45.00, 1.80, 60, 600, 1, 1);

-- Insertar Lotes de Vencimiento
-- Lotes para Paracetamol (ProductoId = 1)
-- Insertamos un lote por vencer pronto y otro lote posterior para verificar FEFO.
INSERT INTO Lotes_Vencimientos (ProductoId, CodigoLote, FechaVencimiento, StockFisico, StockReservado)
VALUES 
(1, 'LOT-P-001', '2026-06-30', 500, 0), -- Vence pronto
(1, 'LOT-P-002', '2027-12-31', 1200, 0); -- Vence después

-- Lotes para Amoxicilina (ProductoId = 2)
INSERT INTO Lotes_Vencimientos (ProductoId, CodigoLote, FechaVencimiento, StockFisico, StockReservado)
VALUES 
(2, 'LOT-A-001', '2026-09-15', 300, 0);

-- Lotes para Clonazepam (ProductoId = 3)
INSERT INTO Lotes_Vencimientos (ProductoId, CodigoLote, FechaVencimiento, StockFisico, StockReservado)
VALUES 
(3, 'LOT-C-001', '2026-08-20', 150, 0);

-- Insertar Interacciones Medicamentosas
-- Supongamos una interacción grave entre el clonazepam y el alcohol o un principio activo específico ficticio B
INSERT INTO Interacciones_Medicamentosas (PrincipioActivoA, PrincipioActivoB, Gravedad, Descripcion)
VALUES 
('Clonazepam', 'Amoxicilina', 'MODERADA', 'La amoxicilina puede alterar el aclaramiento del clonazepam, incrementando somnolencia.'),
('Clonazepam', 'Ketoconazol', 'GRAVE', 'Riesgo elevado de depresión respiratoria y del sistema nervioso central.');

-- Insertar Usuarios de Prueba (PasswordHash son simulaciones, se usaría bcrypt/argon2 en producción)
INSERT INTO Usuarios (Nombre, Username, PasswordHash, Rol) VALUES
('Juan Administrador', 'admin', '$2b$12$EjemploDeHashBcryptParaAdmin1234567890', 'ADMINISTRADOR'),
('Maria Farmaceutica', 'quimica', '$2b$12$EjemploDeHashBcryptParaQuimico123456', 'QUIMICO_FARMACEUTICO'),
('Carlos Cajero', 'cajero', '$2b$12$EjemploDeHashBcryptParaCajero1234567', 'CAJERO');

-- Insertar Pacientes de Prueba (CRM)
INSERT INTO Pacientes (Nombre, TipoDocumento, NumeroDocumento, Telefono, Email, FechaNacimiento, PuntosAcumulados) VALUES
('Pedro Picapiedra', 'DNI', '44445555', '987654321', 'pedro@correo.com', '1985-05-15', 150),
('Vilma Marmol', 'DNI', '77778888', '912345678', 'vilma@correo.com', '1989-10-22', 45);

-- Registrar Alergia para Vilma (Alergia a la Amoxicilina)
INSERT INTO Alergias_Pacientes (PacienteId, PrincipioActivo, Notas) VALUES
(2, 'Amoxicilina', 'Presenta erupción cutánea grave y disnea.');
GO
