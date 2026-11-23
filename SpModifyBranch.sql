USE CompanyDatabase;
GO

DROP PROCEDURE IF EXISTS SpModifyBranch;
GO
CREATE PROCEDURE SpModifyBranch (
	@BranchID INT,
	@NewCompanyID INT = NULL,
	@BranchName NVARCHAR(150) = NULL,
	@BranchEmail NVARCHAR(150) = NULL,
	@PrimaryContact NVARCHAR(50) = NULL,
	@AlternateContact NVARCHAR(50) = NULL,
	@FaxNumber INT = NULL,
	@CurrentUser INT = NULL,
	@Addresses AddressDataType READONLY,
	@UsersToDelete UserDataType READONLY,
	@UsersToAdd UserDataType READONLY
)
AS
BEGIN
	SET NOCOUNT ON;

	-- Declare current date and time
	DECLARE @CurrentDateTime DATETIME2 = SYSDATETIME();
	DECLARE @OldCompanyID INT;

	-- retrieve old company ID
	SELECT @OldCompanyID = CompanyID FROM Branch WHERE BranchID = @BranchID;

	-- Update branch details
	UPDATE Branch
	SET
		CompanyID = ISNULL(@NewCompanyID, CompanyID),
		BranchName = ISNULL(@BranchName, BranchName),
		BranchEmail = ISNULL(@BranchEmail, BranchEmail),
		PrimaryContact = ISNULL(@PrimaryContact, PrimaryContact),
		AlternateContact = ISNULL(@AlternateContact, AlternateContact),
		FaxNumber = ISNULL(@FaxNumber, FaxNumber),
		LastModified = @CurrentDateTime,
		ModifiedBy = @CurrentUser
	WHERE BranchID = @BranchID;

	-- If the company ID is updated, handling the company-branch relationship change
	IF @NewCompanyID IS NOT NULL AND @NewCompanyID != @OldCompanyID
	BEGIN
		-- Update CompanyWithBranch relationship
		DELETE FROM CompanyWithBranch WHERE BranchID = @BranchID;
		INSERT INTO CompanyWithBranch (CompanyID, BranchID, CreatedBy)
		VALUES (@NewCompanyID, @BranchID, @CurrentUser); 
	END

	-- Handle address
	DECLARE @EntityType NVARCHAR(255) = 'Branch';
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
			WHERE EntityID = @BranchID AND EntityType = @EntityType
			AND AddressTypeID = @AddressTypeID
		)
		BEGIN
			UPDATE [Address] SET
				AddressLine1 = @AddressLine1,
				AddressLine2 = @AddressLine2,
				City = @City,
				StateID = @StateID,
				CountryID = @CountryID,
				ZipCode = @ZipCode,
				LastModified = @CurrentDateTime,
				ModifiedBy = @CurrentUser
			WHERE EntityID = @BranchID AND EntityType = @EntityType
			AND AddressTypeID = @AddressTypeID;
		END
		ELSE
		BEGIN
			INSERT INTO [Address]
			(EntityID, EntityType, AddressTypeID, AddressLine1, AddressLine2, City, StateID, CountryID, ZipCode, CreatedBy)
			VALUES
			(@BranchID, @EntityType, @AddressTypeID, @AddressLine1, @AddressLine2, @City, @StateID, @CountryID, @ZipCode, @CurrentUser);
		END
		FETCH NEXT FROM AddressCursor INTO
		@AddressTypeID, @AddressLine1, @AddressLine2, @City, @StateID, @CountryID, @ZipCode;
	END;
	CLOSE AddressCursor;
	DEALLOCATE AddressCursor;

	-- Handle user deletions if requested
	IF (SELECT COUNT(*) FROM @UsersToDelete) > 0
	BEGIN
		DELETE FROM BranchWithUser WHERE BranchID = @BranchID AND UserID IN (SELECT UserID FROM @UsersToDelete);
	END;

	-- Handle user addition if requested
	IF (SELECT COUNT(*) FROM @UsersToAdd) > 0
	BEGIN
		INSERT INTO BranchWithUser (BranchID, UserID, CreatedBy)
		SELECT @BranchID, UserID, @CurrentUser FROM @UsersToAdd;
	END;

	PRINT 'Branch Details Updated Successfully';
END;
GO