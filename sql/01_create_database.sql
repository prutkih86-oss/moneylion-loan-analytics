/* 01_create_database.sql
   Initialize the MoneyLion Analytics database without replacing existing data.
   Target: SQL Server 2017 or later.
*/
USE master;
GO

IF DB_ID(N'MoneyLion_Analytics') IS NULL
BEGIN
    CREATE DATABASE MoneyLion_Analytics;
END;
GO

USE MoneyLion_Analytics;
GO

SELECT DB_NAME() AS database_name;
GO
