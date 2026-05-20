-- ============================================================================
-- ECOFARM - CONSULTAS DE VALIDACIÓN Y CASOS DE PRUEBA
-- ============================================================================
-- Este script contiene consultas estructuradas para validar la arquitectura
-- del Paso 1, cubriendo FEFO, alertas, fracciones y constraints.
-- ============================================================================

USE ECOFARM;
GO

-- ----------------------------------------------------------------------------
-- 1. CONSULTA DE DESPACHO FEFO (First Expired, First Out)
-- ----------------------------------------------------------------------------
-- Propósito: Obtener los lotes disponibles para el Paracetamol 500mg (ProductoId = 1)
--            ordenados de menor a mayor fecha de vencimiento (los que vencen antes).
--            Se excluyen lotes sin stock disponible (StockFisico - StockReservado = 0).
PRINT '=== 1. LOTES DISPONIBLES EN ORDEN FEFO PARA PARACETAMOL ===';
SELECT 
    l.Id AS LoteId,
    p.Nombre AS Producto,
    l.CodigoLote,
    l.FechaVencimiento,
    l.StockFisico AS StockFisicoTotal,
    l.StockReservado,
    (l.StockFisico - l.StockReservado) AS StockDisponible
FROM Lotes_Vencimientos l
INNER JOIN Productos p ON l.ProductoId = p.Id
WHERE l.ProductoId = 1  -- Paracetamol
  AND (l.StockFisico - l.StockReservado) > 0
ORDER BY l.FechaVencimiento ASC;
GO


-- ----------------------------------------------------------------------------
-- 2. CÁLCULO DE STOCK EN CAJAS Y FRACCIONES
-- ----------------------------------------------------------------------------
-- Propósito: Traducir las unidades físicas almacenadas (fracciones mínimas) a
--            un formato comprensible para el usuario humano (Cajas + Fracciones).
--            Ejemplo: Si Paracetamol tiene 1700 tabletas en total y vienen 100 por caja,
--            deberá mostrar 17 Cajas y 0 Fracciones.
PRINT '=== 2. RESUMEN DE STOCK EN CAJAS Y FRACCIONES ===';
SELECT 
    p.Id AS ProductoId,
    p.Nombre AS Producto,
    p.Presentacion,
    p.UnidadesPorCaja,
    SUM(l.StockFisico) AS TotalUnidadesFisicas,
    -- Operación de división entera para obtener las cajas
    (SUM(l.StockFisico) / p.UnidadesPorCaja) AS CajasDisponibles,
    -- Operación residuo (módulo %) para obtener las fracciones sobrantes
    (SUM(l.StockFisico) % p.UnidadesPorCaja) AS FraccionesDisponibles
FROM Productos p
LEFT JOIN Lotes_Vencimientos l ON p.Id = l.ProductoId
GROUP BY p.Id, p.Nombre, p.Presentacion, p.UnidadesPorCaja;
GO


-- ----------------------------------------------------------------------------
-- 3. ALERTA DE ALERGIAS DEL PACIENTE (CRM + POS)
-- ----------------------------------------------------------------------------
-- Propósito: Al seleccionar un paciente en el POS, verificar si tiene alergias registradas
--            a los principios activos de los productos que intenta comprar.
--            Probaremos con el Paciente 2 (Vilma) que es alérgica a la 'Amoxicilina' (Producto 2).
PRINT '=== 3. VALIDACIÓN DE ALERGIAS PARA PACIENTE (VILMA MARMOL) ===';
DECLARE @PacienteId INT = 2; -- Vilma Marmol
DECLARE @ProductoId INT = 2; -- Amoxicilina 500mg

SELECT 
    pac.Nombre AS Paciente,
    p.Nombre AS ProductoPorComprar,
    p.PrincipioActivo,
    al.Notas AS DetalleAlergia,
    'ALERTA_CRITICA' AS NivelRiesgo
FROM Pacientes pac
INNER JOIN Alergias_Pacientes al ON pac.Id = al.PacienteId
INNER JOIN Productos p ON p.Id = @ProductoId
WHERE pac.Id = @PacienteId
  AND p.PrincipioActivo = al.PrincipioActivo;
GO


-- ----------------------------------------------------------------------------
-- 4. DETECCIÓN DE INTERACCIONES MEDICAMENTOSAS EN EL CARRITO
-- ----------------------------------------------------------------------------
-- Propósito: Si el cajero ingresa múltiples productos en la misma orden,
--            el sistema debe validar si existen interacciones registradas.
--            Probaremos evaluando un carrito con 'Amoxicilina' y 'Clonazepam'.
PRINT '=== 4. VALIDACIÓN DE INTERACCIONES MEDICAMENTOSAS EN EL CARRITO ===';
-- Simulación de los productos en el carrito (ID 2 y ID 3)
WITH Carrito AS (
    SELECT Id, Nombre, PrincipioActivo FROM Productos WHERE Id IN (2, 3)
)
SELECT 
    c1.Nombre AS Producto1,
    c1.PrincipioActivo AS Principio1,
    c2.Nombre AS Producto2,
    c2.PrincipioActivo AS Principio2,
    int.Gravedad,
    int.Descripcion AS Advertencia
FROM Carrito c1
CROSS JOIN Carrito c2
INNER JOIN Interacciones_Medicamentosas int 
   ON (c1.PrincipioActivo = int.PrincipioActivoA AND c2.PrincipioActivo = int.PrincipioActivoB)
   OR (c1.PrincipioActivo = int.PrincipioActivoB AND c2.PrincipioActivo = int.PrincipioActivoA)
WHERE c1.Id < c2.Id; -- Evita combinaciones duplicadas reflejas (A-B y B-A)
GO


-- ----------------------------------------------------------------------------
-- 5. PRUEBAS DE CONSTRANT INTEGRIDAD (SIMULACIÓN DE FALLOS ESPERADOS)
-- ----------------------------------------------------------------------------

-- A. Intento de stock negativo en Lote (Debe fallar por CHK_Lotes_StockFisico)
PRINT '=== 5A. INTENTO DE STOCK FÍSICO NEGATIVO (DEBE ARROJAR ERROR) ===';
BEGIN TRY
    INSERT INTO Lotes_Vencimientos (ProductoId, CodigoLote, FechaVencimiento, StockFisico, StockReservado)
    VALUES (1, 'LOT-FALLIDO', '2027-01-01', -10, 0);
END TRY
BEGIN CATCH
    PRINT 'ERROR CONTROLADO CON ÉXITO: ' + ERROR_MESSAGE();
END CATCH;
GO

-- B. Intento de sobre-reserva en Lote (Debe fallar por CHK_Lotes_ReservaCoherente)
PRINT '=== 5B. INTENTO DE RESERVAR MÁS DE LO EXISTENTE (DEBE ARROJAR ERROR) ===';
BEGIN TRY
    INSERT INTO Lotes_Vencimientos (ProductoId, CodigoLote, FechaVencimiento, StockFisico, StockReservado)
    VALUES (1, 'LOT-SOBRERESERVA', '2027-01-01', 50, 60); -- Reserva 60 > Fisico 50
END TRY
BEGIN CATCH
    PRINT 'ERROR CONTROLADO CON ÉXITO: ' + ERROR_MESSAGE();
END CATCH;
GO

-- C. Intento de registrar ajuste en Kardex sin justificación (Debe fallar por CHK_Kardex_AjusteJustificado)
PRINT '=== 5C. AJUSTE EN KARDEX SIN JUSTIFICACIÓN (DEBE ARROJAR ERROR) ===';
BEGIN TRY
    INSERT INTO Kardex (ProductoId, LoteId, TipoMovimiento, Cantidad, StockAnterior, StockNuevo, CostoUnitario, UsuarioId, Justificacion)
    VALUES (1, 1, 'AJUSTE_FALTANTE', -5, 500, 495, 0.15, 3, NULL); -- Justificación NULL
END TRY
BEGIN CATCH
    PRINT 'ERROR CONTROLADO CON ÉXITO: ' + ERROR_MESSAGE();
END CATCH;
GO
