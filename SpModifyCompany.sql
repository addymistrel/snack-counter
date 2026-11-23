USE CompanyDatabase;
GO

CREATE OR ALTER PROCEDURE SpModifyCompany (
    @CompanyID INT,
    @CompanyName NVARCHAR(150) = NULL,
    @CompanyEmail NVARCHAR(150) = NULL,
    @PrimaryContact NVARCHAR(50) = NULL,
    @AlternateContact NVARCHAR(50) = NULL,
    @FaxNumber INT = NULL,
    @RegionalManagerID INT = NULL,
	@CurrentUser INT = NULL,
    @Addresses AddressDataType READONLY,
    @BranchesToDetach BranchDataType READONLY,
	@BranchesToAdd BranchDataType READONLY
)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @CurrentDateTime DATETIME2 = SYSDATETIME();

    -- Update Company Details
    UPDATE Company
    SET 
        CompanyName = ISNULL(@CompanyName, CompanyName),
        CompanyEmail = ISNULL(@CompanyEmail, CompanyEmail),
        PrimaryContact = ISNULL(@PrimaryContact, PrimaryContact),
        AlternateContact = ISNULL(@AlternateContact, AlternateContact),
        FaxNumber = ISNULL(@FaxNumber, FaxNumber),
        RegionalManagerID = @RegionalManagerID,
        LastModified = @CurrentDateTime,
		ModifiedBy = @CurrentUser
    WHERE CompanyID = @CompanyID;

    -- Handling Address Updates
    DECLARE @EntityType NVARCHAR(255) = 'Company';
    DECLARE
        @AddressTypeID INT,
        @AddressLine1 NVARCHAR(255),
        @AddressLine2 NVARCHAR(255),
        @City NVARCHAR(255),
        @StateID INT,
        @CountryID INT,
        @ZipCode NVARCHAR(50);

    DECLARE AddressCursor CURSOR FOR
    SELECT AddressTypeID, AddressLine1, AddressLine2, City, StateID, CountryID, ZipCode
    FROM @Addresses;

    OPEN AddressCursor;
    FETCH NEXT FROM AddressCursor INTO
        @AddressTypeID, @AddressLine1, @AddressLine2, @City, @StateID, @CountryID, @ZipCode;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        IF EXISTS (
            SELECT 1 FROM [Address]
            WHERE EntityID = @CompanyID AND EntityType = @EntityType
            AND AddressTypeID = @AddressTypeID
        )
        BEGIN
            UPDATE [Address]
            SET 
                AddressLine1 = @AddressLine1,
                AddressLine2 = @AddressLine2,
                City = @City,
                StateID = @StateID,
                CountryID = @CountryID,
                ZipCode = @ZipCode,
                LastModified = @CurrentDateTime,
				ModifiedBy = @CurrentUser
            WHERE EntityID = @CompanyID AND EntityType = @EntityType
            AND AddressTypeID = @AddressTypeID;
        END
        ELSE
        BEGIN
            INSERT INTO [Address] 
            (EntityID, EntityType, AddressTypeID, AddressLine1, AddressLine2, City, StateID, CountryID, ZipCode, CreatedBy)
            VALUES 
            (@CompanyID, @EntityType, @AddressTypeID, @AddressLine1, @AddressLine2, @City, @StateID, @CountryID, @ZipCode, @CurrentUser);
        END;
        FETCH NEXT FROM AddressCursor INTO
            @AddressTypeID, @AddressLine1, @AddressLine2, @City, @StateID, @CountryID, @ZipCode;
    END;
    CLOSE AddressCursor;
    DEALLOCATE AddressCursor;

    -- Detach Branches (Set CompanyID = NULL)
    IF EXISTS (SELECT 1 FROM @BranchesToDetach)
    BEGIN
        -- Remove from CompanyWithBranch table
        DELETE FROM CompanyWithBranch 
        WHERE BranchID IN (SELECT BranchID FROM @BranchesToDetach)
        AND CompanyID = @CompanyID;

        -- Set CompanyID to NULL in Branch table
        UPDATE Branch 
        SET CompanyID = NULL
        WHERE BranchID IN (SELECT BranchID FROM @BranchesToDetach)
        AND CompanyID = @CompanyID;
    END;

	IF EXISTS (SELECT 1 FROM @BranchesToAdd)
	BEGIN
		-- Adding New Branches To Company
		INSERT INTO CompanyWithBranch (CompanyID, BranchID, CreatedBy)
		SELECT @CompanyID, BranchID, @CurrentUser FROM @BranchesToAdd;
	END

    PRINT 'Company details updated successfully';
END;
GO
