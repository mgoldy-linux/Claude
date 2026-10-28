-- READ-ONLY. Run in SSMS against P21Dev.allsurfaces.com BEFORE restoring P21Play.
-- Lists work that exists only in Play and will be lost by the restore: objects/rows changed since the
-- last restore. Anything you want to keep: script it out (or confirm it is already in Prod, deployed
-- BEFORE the backup being restored was taken -- see result 1). Nothing here writes anything.
USE [P21Play];
GO
SET NOCOUNT ON;

-- 1. When was Play last restored, and from which backup? Compare backup_finish_date to your Prod deploy times.
SELECT TOP (3) rh.restore_date, bs.database_name AS source_db, bs.backup_start_date, bs.backup_finish_date
FROM msdb.dbo.restorehistory rh
JOIN msdb.dbo.backupset bs ON bs.backup_set_id = rh.backup_set_id
WHERE rh.destination_database_name = 'P21Play'
ORDER BY rh.restore_date DESC;

DECLARE @since DATETIME = (SELECT MAX(restore_date) FROM msdb.dbo.restorehistory WHERE destination_database_name = 'P21Play');
SELECT @since AS since_last_restore;

-- 2. Objects created/modified since the last restore (excludes MS-shipped).
SELECT o.type_desc, SCHEMA_NAME(o.schema_id) AS schema_name, o.name, o.create_date, o.modify_date,
       CASE WHEN o.name LIKE 'kb[_]%' OR o.name LIKE 'js[_]%' OR o.name LIKE 'ds[_]%' THEN 'KB/JS/DS FLAG' END AS kbjs_flag
FROM sys.objects o
WHERE o.is_ms_shipped = 0 AND o.type IN ('U','V','P','FN','IF','TF','TR') AND o.modify_date > @since
ORDER BY o.modify_date DESC;

-- 3. Rows maintained since the last restore in the tables that hold Play-only config (only tables that have the column).
DECLARE @t TABLE (n SYSNAME);
INSERT @t VALUES ('business_rule'),('alert_type'),('alert_implementation'),('alert_task'),('alert_recipient'),
                 ('portal_user_defined'),('pc_user_def'),('system_setting'),('scheduled_import_master');
DECLARE @n SYSNAME, @sql NVARCHAR(MAX);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT n FROM @t;
OPEN c; FETCH NEXT FROM c INTO @n;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF OBJECT_ID('dbo.' + @n) IS NULL            PRINT @n + ': table not found';
    ELSE IF COL_LENGTH('dbo.' + @n, 'date_last_modified') IS NULL PRINT @n + ': no date_last_modified column -- check by hand';
    ELSE
    BEGIN
        SET @sql = N'SELECT ''' + @n + N''' AS tbl, * FROM dbo.' + QUOTENAME(@n) + N' WHERE date_last_modified > @s ORDER BY date_last_modified DESC';
        EXEC sp_executesql @sql, N'@s DATETIME', @s = @since;
    END
    FETCH NEXT FROM c INTO @n;
END
CLOSE c; DEALLOCATE c;

-- 4. Play-only users: active app users to re-create after the restore (compare to Prod; row won't survive if fully deleted).
SELECT u.id, u.role_uid, u.delete_flag, p.user_skey, p.first_name
FROM dbo.users u
LEFT JOIN dbo.pc_user_def p ON p.user_id = u.id
WHERE u.delete_flag = 'N'
ORDER BY p.user_skey DESC;
