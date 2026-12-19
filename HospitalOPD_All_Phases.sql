-- =============================================================================
-- Hospital Appointment, Doctor, and Lab-Test Management System
-- Combined MySQL 8.0+ Workbench Script (All Phases: Phase 1 → Phase 4)
-- Student: Akshat Mehta | Roll No.: 2510992989 | Section: G-10
-- Database: HospitalOPD
-- =============================================================================

-- =============================================================================
-- PHASE 1: REQUIREMENTS SPECIFICATION (Summary Reference — No DDL in Phase 1)
-- =============================================================================
-- Core Workflows:
--   1. Book appointment (patient selects doctor & slot; receptionist creates it)
--   2. Complete consultation (doctor records diagnosis & requests 0..N lab tests)
--   3. Process lab test (sample collection, report approval, invoice & payment)
--
-- Key Business Rules Implemented in Phases 3 & 4:
--   Rule 1:  Each Doctor belongs to 1 active Specialty; Specialty has 0..N Doctors.
--   Rule 2:  No double-booking of a Doctor at the same active date/time slot.
--   Rule 3-4:Each Appointment belongs to 1 Patient and 1 Doctor.
--   Rule 6:  1 Appointment produces 0..1 Consultation.
--   Rule 7:  1 Consultation requests 0..N Test Orders.
--   Rule 8:  Non-cancelled Test Order contains >= 1 Test Order Item (weak entity).
--   Rule 9:  Each Test Order Item requests 1 active Lab Test.
--   Rule 10: Each Test Order Item has 0..1 Sample Collection.
--   Rule 11: Each valid Sample Collection produces 0..1 Lab Report.
--   Rule 12: Payments cannot exceed Invoice GrandTotal.
--   Rule 13: TotalAmount, Subtotal, Discount, GrandTotal are derived values.

-- =============================================================================
-- PHASE 2: CONCEPTUAL ER MODELLING (Summary Reference — No DDL in Phase 2)
-- =============================================================================
-- 12 Entities (11 Strong + 1 Weak):
--   Strong: Patient, Specialty, Doctor, Appointment, Consultation, LabTest,
--           TestOrder, SampleCollection, LabReport, Invoice, Payment
--   Weak:   TestOrderItem (owned by TestOrder; partial key = LineNo)
--
-- Special ER Constructs Mapped to Phase 3 Tables:
--   - Composite Patient.Address        -> HouseStreet, Locality, City, PINCode
--   - Multivalued Patient.ContactNumber -> PatientContact table
--   - M:N TestOrder <-> LabTest        -> TestOrderItem (with TestPrice, statuses)
--   - Identifying relationship         -> TestOrder (1..N) contains TestOrderItem (1..1)

CREATE DATABASE IF NOT EXISTS HospitalOPD;
USE HospitalOPD;

-- =============================================================================
-- PHASE 3: NORMALIZED SCHEMA (13 BCNF TABLES)
-- =============================================================================

CREATE TABLE IF NOT EXISTS Patient (
    PatientID BIGINT PRIMARY KEY,
    FullName VARCHAR(120) NOT NULL,
    DateOfBirth DATE,
    Gender VARCHAR(20),
    HouseStreet VARCHAR(160),
    Locality VARCHAR(100),
    City VARCHAR(80),
    PINCode CHAR(6),
    Status VARCHAR(15) NOT NULL DEFAULT 'Active'
);

CREATE TABLE IF NOT EXISTS PatientContact (
    PatientID BIGINT NOT NULL,
    ContactNumber VARCHAR(20) NOT NULL,
    PRIMARY KEY (PatientID, ContactNumber),
    FOREIGN KEY (PatientID) REFERENCES Patient(PatientID)
);

CREATE TABLE IF NOT EXISTS Specialty (
    SpecialtyID INT PRIMARY KEY,
    SpecialtyName VARCHAR(100) NOT NULL UNIQUE,
    Description VARCHAR(255),
    ActiveStatus BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS Doctor (
    DoctorID BIGINT PRIMARY KEY,
    SpecialtyID INT NOT NULL,
    FullName VARCHAR(120) NOT NULL,
    RegistrationNo VARCHAR(40) NOT NULL UNIQUE,
    ConsultationFee DECIMAL(10,2) NOT NULL CHECK (ConsultationFee >= 0),
    ActiveStatus BOOLEAN NOT NULL DEFAULT TRUE,
    FOREIGN KEY (SpecialtyID) REFERENCES Specialty(SpecialtyID)
);

CREATE TABLE IF NOT EXISTS Appointment (
    AppointmentID BIGINT PRIMARY KEY,
    PatientID BIGINT NOT NULL,
    DoctorID BIGINT NOT NULL,
    AppointmentDateTime DATETIME NOT NULL,
    ReasonForVisit VARCHAR(255),
    BookingTime DATETIME NOT NULL,
    TokenNo VARCHAR(20),
    Status VARCHAR(15) NOT NULL CHECK (Status IN ('Booked', 'Arrived', 'Completed', 'Cancelled', 'No-show')),
    FOREIGN KEY (PatientID) REFERENCES Patient(PatientID),
    FOREIGN KEY (DoctorID) REFERENCES Doctor(DoctorID)
);

CREATE TABLE IF NOT EXISTS Consultation (
    ConsultationID BIGINT PRIMARY KEY,
    AppointmentID BIGINT NOT NULL UNIQUE,
    Symptoms TEXT,
    DiagnosisSummary TEXT,
    FollowUpDate DATE,
    ConsultationDateTime DATETIME NOT NULL,
    FOREIGN KEY (AppointmentID) REFERENCES Appointment(AppointmentID)
);

CREATE TABLE IF NOT EXISTS LabTest (
    LabTestID INT PRIMARY KEY,
    TestName VARCHAR(120) NOT NULL UNIQUE,
    Category VARCHAR(80),
    SampleType VARCHAR(60),
    PreparationInstructions VARCHAR(255),
    StandardPrice DECIMAL(10,2) NOT NULL CHECK (StandardPrice >= 0),
    ActiveStatus BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS TestOrder (
    TestOrderID BIGINT PRIMARY KEY,
    ConsultationID BIGINT NOT NULL,
    OrderedAt DATETIME NOT NULL,
    Priority VARCHAR(15) NOT NULL CHECK (Priority IN ('Routine', 'Urgent', 'STAT')),
    Status VARCHAR(25) NOT NULL CHECK (Status IN ('Ordered', 'Sample Collected', 'Processing', 'Report Ready', 'Cancelled')),
    TotalAmount DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (TotalAmount >= 0),
    FOREIGN KEY (ConsultationID) REFERENCES Consultation(ConsultationID)
);

CREATE TABLE IF NOT EXISTS TestOrderItem (
    TestOrderID BIGINT NOT NULL,
    LineNo SMALLINT NOT NULL CHECK (LineNo > 0),
    LabTestID INT NOT NULL,
    TestPrice DECIMAL(10,2) NOT NULL CHECK (TestPrice >= 0),
    ItemStatus VARCHAR(20) NOT NULL,
    ResultStatus VARCHAR(20),
    PRIMARY KEY (TestOrderID, LineNo),
    FOREIGN KEY (TestOrderID) REFERENCES TestOrder(TestOrderID),
    FOREIGN KEY (LabTestID) REFERENCES LabTest(LabTestID)
);

CREATE TABLE IF NOT EXISTS SampleCollection (
    SampleID BIGINT PRIMARY KEY,
    TestOrderID BIGINT NOT NULL,
    LineNo SMALLINT NOT NULL,
    Barcode VARCHAR(50) NOT NULL UNIQUE,
    CollectedAt DATETIME NOT NULL,
    CollectedBy VARCHAR(120) NOT NULL,
    Status VARCHAR(25) NOT NULL CHECK (Status IN ('Collected', 'Rejected', 'Recollection Required', 'Cancelled')),
    UNIQUE (TestOrderID, LineNo),
    FOREIGN KEY (TestOrderID, LineNo) REFERENCES TestOrderItem(TestOrderID, LineNo)
);

CREATE TABLE IF NOT EXISTS LabReport (
    ReportID BIGINT PRIMARY KEY,
    SampleID BIGINT NOT NULL UNIQUE,
    Result TEXT NOT NULL,
    ReferenceRange VARCHAR(255),
    ApprovedBy VARCHAR(120),
    ApprovedAt DATETIME,
    Status VARCHAR(15) NOT NULL CHECK (Status IN ('Draft', 'Processing', 'Approved', 'Rejected')),
    FOREIGN KEY (SampleID) REFERENCES SampleCollection(SampleID),
    CHECK ((Status <> 'Approved') OR (ApprovedBy IS NOT NULL AND ApprovedAt IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS Invoice (
    InvoiceID BIGINT PRIMARY KEY,
    PatientID BIGINT NOT NULL,
    AppointmentID BIGINT NOT NULL UNIQUE,
    Subtotal DECIMAL(10,2) NOT NULL CHECK (Subtotal >= 0),
    Discount DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (Discount >= 0),
    GrandTotal DECIMAL(10,2) NOT NULL CHECK (GrandTotal >= 0 AND GrandTotal = Subtotal - Discount),
    Status VARCHAR(15) NOT NULL,
    FOREIGN KEY (PatientID) REFERENCES Patient(PatientID),
    FOREIGN KEY (AppointmentID) REFERENCES Appointment(AppointmentID)
);

CREATE TABLE IF NOT EXISTS Payment (
    PaymentID BIGINT PRIMARY KEY,
    InvoiceID BIGINT NOT NULL,
    Amount DECIMAL(10,2) NOT NULL CHECK (Amount > 0),
    Method VARCHAR(20) NOT NULL,
    PaidAt DATETIME NOT NULL,
    Status VARCHAR(15) NOT NULL CHECK (Status IN ('Pending', 'Successful', 'Failed', 'Refunded')),
    FOREIGN KEY (InvoiceID) REFERENCES Invoice(InvoiceID)
);

-- =============================================================================
-- PHASE 3: SAMPLE DATA
-- =============================================================================

INSERT IGNORE INTO Patient VALUES (1, 'Aarav Sharma', '2003-04-12', 'Male', '12 Lake Road', 'Model Town', 'Ludhiana', '141002', 'Active');
INSERT IGNORE INTO PatientContact VALUES (1, '9876500001'), (1, '9876500002');
INSERT IGNORE INTO Specialty VALUES (10, 'Cardiology', 'Heart and vascular care', TRUE);
INSERT IGNORE INTO Doctor VALUES (101, 10, 'Dr Meera Kapoor', 'REG-101', 700.00, TRUE);
INSERT IGNORE INTO Appointment VALUES (1001, 1, 101, '2026-11-20 10:00:00', 'Chest discomfort', '2026-11-13 09:00:00', 'A12', 'Booked');
INSERT IGNORE INTO Consultation VALUES (2001, 1001, 'Intermittent discomfort', 'Clinical assessment recorded', NULL, '2026-11-20 10:15:00');
INSERT IGNORE INTO LabTest VALUES (301, 'Lipid Profile', 'Biochemistry', 'Blood', 'Fasting as advised', 850.00, TRUE);
INSERT IGNORE INTO TestOrder VALUES (4001, 2001, '2026-11-20 10:30:00', 'Routine', 'Ordered', 850.00);
INSERT IGNORE INTO TestOrderItem VALUES (4001, 1, 301, 850.00, 'Ordered', 'Pending');
INSERT IGNORE INTO SampleCollection VALUES (5001, 4001, 1, 'BC-5001', '2026-11-20 11:00:00', 'Lab Technician 1', 'Collected');
INSERT IGNORE INTO LabReport VALUES (6001, 5001, 'Example result recorded for demonstration', 'As per laboratory reference range', 'Lab Supervisor', '2026-11-21 09:00:00', 'Approved');
INSERT IGNORE INTO Invoice VALUES (7001, 1, 1001, 1550.00, 50.00, 1500.00, 'Partially Paid');
INSERT IGNORE INTO Payment VALUES (8001, 7001, 1000.00, 'UPI', '2026-11-20 11:30:00', 'Successful');

-- =============================================================================
-- PHASE 4: STORED PROGRAMMING & AUTOMATION (8 OBJECTS)
-- =============================================================================

-- 1. Cursor Program 1 — Appointment Schedule Worklist
DROP PROCEDURE IF EXISTS sp_build_appointment_worklist;
DELIMITER $$
CREATE PROCEDURE sp_build_appointment_worklist(
    IN p_appointment_date DATE,
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_appointment_id BIGINT;
    DECLARE v_patient_name VARCHAR(120);
    DECLARE v_doctor_name VARCHAR(120);
    DECLARE v_slot DATETIME;
    DECLARE v_status VARCHAR(15);

    DECLARE cur_appointments CURSOR FOR
        SELECT a.AppointmentID, p.FullName, d.FullName,
               a.AppointmentDateTime, a.Status
        FROM Appointment a
        JOIN Patient p ON p.PatientID = a.PatientID
        JOIN Doctor d ON d.DoctorID = a.DoctorID
        WHERE DATE(a.AppointmentDateTime) = p_appointment_date
        ORDER BY a.AppointmentDateTime, d.FullName;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET p_message = 'Error while building the appointment worklist.';
    END;

    DROP TEMPORARY TABLE IF EXISTS AppointmentWorklist;
    CREATE TEMPORARY TABLE AppointmentWorklist (
        AppointmentID BIGINT,
        PatientName VARCHAR(120),
        DoctorName VARCHAR(120),
        AppointmentDateTime DATETIME,
        AppointmentStatus VARCHAR(15)
    );

    OPEN cur_appointments;
    appointment_loop: LOOP
        FETCH cur_appointments
        INTO v_appointment_id, v_patient_name, v_doctor_name, v_slot, v_status;
        IF v_done THEN
            LEAVE appointment_loop;
        END IF;
        INSERT INTO AppointmentWorklist
        VALUES (v_appointment_id, v_patient_name, v_doctor_name, v_slot, v_status);
    END LOOP;
    CLOSE cur_appointments;

    SET p_message = 'Appointment worklist generated successfully.';
END$$
DELIMITER ;

-- 2. Cursor Program 2 — Lab Order Review Worklist
DROP PROCEDURE IF EXISTS sp_build_lab_order_worklist;
DELIMITER $$
CREATE PROCEDURE sp_build_lab_order_worklist(
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_order_id BIGINT;
    DECLARE v_order_status VARCHAR(25);
    DECLARE v_item_count INT;
    DECLARE v_calculated_total DECIMAL(10,2);

    DECLARE cur_lab_orders CURSOR FOR
        SELECT o.TestOrderID, o.Status,
               COUNT(i.LineNo),
               COALESCE(SUM(i.TestPrice), 0.00)
        FROM TestOrder o
        LEFT JOIN TestOrderItem i ON i.TestOrderID = o.TestOrderID
        WHERE o.Status <> 'Cancelled'
        GROUP BY o.TestOrderID, o.Status
        ORDER BY o.OrderedAt, o.TestOrderID;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET p_message = 'Error while building the lab order worklist.';
    END;

    DROP TEMPORARY TABLE IF EXISTS LabOrderReview;
    CREATE TEMPORARY TABLE LabOrderReview (
        TestOrderID BIGINT,
        OrderStatus VARCHAR(25),
        NumberOfItems INT,
        CalculatedItemTotal DECIMAL(10,2)
    );

    OPEN cur_lab_orders;
    lab_loop: LOOP
        FETCH cur_lab_orders
        INTO v_order_id, v_order_status, v_item_count, v_calculated_total;
        IF v_done THEN
            LEAVE lab_loop;
        END IF;
        INSERT INTO LabOrderReview
        VALUES (v_order_id, v_order_status, v_item_count, v_calculated_total);
    END LOOP;
    CLOSE cur_lab_orders;

    SET p_message = 'Lab order review worklist generated successfully.';
END$$
DELIMITER ;

-- 3. Stored Procedure 1 — Book an Appointment
DROP PROCEDURE IF EXISTS sp_book_appointment;
DELIMITER $$
CREATE PROCEDURE sp_book_appointment(
    IN p_appointment_id BIGINT,
    IN p_patient_id BIGINT,
    IN p_doctor_id BIGINT,
    IN p_appointment_datetime DATETIME,
    IN p_reason VARCHAR(255),
    IN p_token_no VARCHAR(20),
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_patient_count INT DEFAULT 0;
    DECLARE v_doctor_count INT DEFAULT 0;
    DECLARE v_conflict_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Booking failed. Check the input values and database constraints.';
    END;

    START TRANSACTION;

    IF p_appointment_datetime <= NOW() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Appointment must be in the future.';
    END IF;

    SELECT COUNT(*) INTO v_patient_count
    FROM Patient
    WHERE PatientID = p_patient_id AND Status = 'Active';

    IF v_patient_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Patient does not exist or is not active.';
    END IF;

    SELECT COUNT(*) INTO v_doctor_count
    FROM Doctor d
    JOIN Specialty s ON s.SpecialtyID = d.SpecialtyID
    WHERE d.DoctorID = p_doctor_id
      AND d.ActiveStatus = TRUE
      AND s.ActiveStatus = TRUE;

    IF v_doctor_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Doctor or specialty is inactive or unavailable.';
    END IF;

    SELECT COUNT(*) INTO v_conflict_count
    FROM Appointment
    WHERE DoctorID = p_doctor_id
      AND AppointmentDateTime = p_appointment_datetime
      AND Status IN ('Booked', 'Arrived');

    IF v_conflict_count > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Doctor already has an active appointment in this slot.';
    END IF;

    INSERT INTO Appointment
        (AppointmentID, PatientID, DoctorID, AppointmentDateTime,
         ReasonForVisit, BookingTime, TokenNo, Status)
    VALUES
        (p_appointment_id, p_patient_id, p_doctor_id, p_appointment_datetime,
         p_reason, NOW(), p_token_no, 'Booked');

    COMMIT;
    SET p_message = 'Appointment booked successfully.';
END$$
DELIMITER ;

-- 4. Stored Procedure 2 — Record an Invoice Payment
DROP PROCEDURE IF EXISTS sp_record_invoice_payment;
DELIMITER $$
CREATE PROCEDURE sp_record_invoice_payment(
    IN p_payment_id BIGINT,
    IN p_invoice_id BIGINT,
    IN p_amount DECIMAL(10,2),
    IN p_method VARCHAR(20),
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_grand_total DECIMAL(10,2);
    DECLARE v_paid_so_far DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_invoice_missing BOOLEAN DEFAULT FALSE;
    DECLARE v_new_paid_total DECIMAL(10,2);

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_invoice_missing = TRUE;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Payment was not recorded. Verify the invoice and payment details.';
    END;

    START TRANSACTION;

    IF p_amount IS NULL OR p_amount <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment amount must be greater than zero.';
    END IF;

    SELECT GrandTotal INTO v_grand_total
    FROM Invoice
    WHERE InvoiceID = p_invoice_id
    FOR UPDATE;

    IF v_invoice_missing THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Invoice does not exist.';
    END IF;

    SELECT COALESCE(SUM(Amount), 0.00) INTO v_paid_so_far
    FROM Payment
    WHERE InvoiceID = p_invoice_id AND Status = 'Successful';

    IF v_paid_so_far + p_amount > v_grand_total THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment would exceed the invoice grand total.';
    END IF;

    INSERT INTO Payment (PaymentID, InvoiceID, Amount, Method, PaidAt, Status)
    VALUES (p_payment_id, p_invoice_id, p_amount, p_method, NOW(), 'Successful');

    SET v_new_paid_total = v_paid_so_far + p_amount;

    UPDATE Invoice
    SET Status = CASE
        WHEN v_new_paid_total >= v_grand_total THEN 'Paid'
        ELSE 'Partially Paid'
    END
    WHERE InvoiceID = p_invoice_id;

    COMMIT;
    SET p_message = 'Payment recorded successfully.';
END$$
DELIMITER ;

-- 5. Function 1 — Calculate Patient Age
DROP FUNCTION IF EXISTS fn_patient_age;
DELIMITER $$
CREATE FUNCTION fn_patient_age(p_patient_id BIGINT)
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_dob DATE DEFAULT NULL;
    DECLARE v_missing BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_missing = TRUE;

    SELECT DateOfBirth INTO v_dob
    FROM Patient
    WHERE PatientID = p_patient_id;

    IF v_missing OR v_dob IS NULL OR v_dob > CURDATE() THEN
        RETURN NULL;
    END IF;

    RETURN TIMESTAMPDIFF(YEAR, v_dob, CURDATE());
END$$
DELIMITER ;

-- 6. Function 2 — Calculate Invoice Outstanding Balance
DROP FUNCTION IF EXISTS fn_invoice_balance;
DELIMITER $$
CREATE FUNCTION fn_invoice_balance(p_invoice_id BIGINT)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
    DECLARE v_grand_total DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_paid DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_missing BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_missing = TRUE;

    SELECT GrandTotal INTO v_grand_total
    FROM Invoice
    WHERE InvoiceID = p_invoice_id;

    IF v_missing THEN
        RETURN -1.00;
    END IF;

    SELECT COALESCE(SUM(Amount), 0.00) INTO v_paid
    FROM Payment
    WHERE InvoiceID = p_invoice_id AND Status = 'Successful';

    RETURN GREATEST(v_grand_total - v_paid, 0.00);
END$$
DELIMITER ;

-- 7. Trigger 1 — Prevent Doctor Double-Booking
DROP TRIGGER IF EXISTS trg_prevent_doctor_double_booking;
DELIMITER $$
CREATE TRIGGER trg_prevent_doctor_double_booking
BEFORE INSERT ON Appointment
FOR EACH ROW
BEGIN
    DECLARE v_conflicts INT DEFAULT 0;

    IF NEW.Status IN ('Booked', 'Arrived') THEN
        IF NEW.AppointmentDateTime <= NOW() THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Appointment must be in the future.';
        END IF;

        SELECT COUNT(*) INTO v_conflicts
        FROM Appointment
        WHERE DoctorID = NEW.DoctorID
          AND AppointmentDateTime = NEW.AppointmentDateTime
          AND Status IN ('Booked', 'Arrived');

        IF v_conflicts > 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Doctor already has an active appointment in this slot.';
        END IF;
    END IF;
END$$
DELIMITER ;

-- 8. Trigger 2 — Prevent Invoice Overpayment
DROP TRIGGER IF EXISTS trg_prevent_invoice_overpayment;
DELIMITER $$
CREATE TRIGGER trg_prevent_invoice_overpayment
BEFORE INSERT ON Payment
FOR EACH ROW
BEGIN
    DECLARE v_grand_total DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_paid_so_far DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_invoice_missing BOOLEAN DEFAULT FALSE;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_invoice_missing = TRUE;

    IF NEW.Amount IS NULL OR NEW.Amount <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment amount must be greater than zero.';
    END IF;

    SELECT GrandTotal INTO v_grand_total
    FROM Invoice
    WHERE InvoiceID = NEW.InvoiceID;

    IF v_invoice_missing THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Payment invoice does not exist.';
    END IF;

    IF NEW.Status = 'Successful' THEN
        SELECT COALESCE(SUM(Amount), 0.00) INTO v_paid_so_far
        FROM Payment
        WHERE InvoiceID = NEW.InvoiceID AND Status = 'Successful';

        IF v_paid_so_far + NEW.Amount > v_grand_total THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Payment would exceed the invoice grand total.';
        END IF;
    END IF;
END$$
DELIMITER ;

-- =============================================================================
-- VERIFICATION & EXECUTION QUERIES (Safe to run)
-- =============================================================================

-- Phase 3 JOIN checks
SELECT p.PatientID, p.FullName, a.AppointmentID, a.AppointmentDateTime, d.FullName AS Doctor, s.SpecialtyName
FROM Patient p
JOIN Appointment a ON a.PatientID = p.PatientID
JOIN Doctor d ON d.DoctorID = a.DoctorID
JOIN Specialty s ON s.SpecialtyID = d.SpecialtyID;

SELECT c.ConsultationID, o.TestOrderID, i.LineNo, l.TestName, i.TestPrice
FROM Consultation c
JOIN TestOrder o ON o.ConsultationID = c.ConsultationID
JOIN TestOrderItem i ON i.TestOrderID = o.TestOrderID
JOIN LabTest l ON l.LabTestID = i.LabTestID;

SELECT sc.SampleID, sc.Barcode, lr.ReportID, lr.Status, lr.Result
FROM SampleCollection sc
LEFT JOIN LabReport lr ON lr.SampleID = sc.SampleID;

SELECT inv.InvoiceID, inv.GrandTotal,
       SUM(CASE WHEN pay.Status = 'Successful' THEN pay.Amount ELSE 0 END) AS SuccessfulPaid
FROM Invoice inv
LEFT JOIN Payment pay ON pay.InvoiceID = inv.InvoiceID
GROUP BY inv.InvoiceID, inv.GrandTotal;

-- Phase 4 Cursor & Function demos
CALL sp_build_appointment_worklist('2026-11-20', @msg_appt);
SELECT @msg_appt AS Message;
SELECT * FROM AppointmentWorklist ORDER BY AppointmentDateTime;

CALL sp_build_lab_order_worklist(@msg_lab);
SELECT @msg_lab AS Message;
SELECT * FROM LabOrderReview ORDER BY TestOrderID;

SELECT PatientID, FullName, fn_patient_age(PatientID) AS AgeYears
FROM Patient WHERE PatientID = 1;

SELECT InvoiceID, GrandTotal, fn_invoice_balance(InvoiceID) AS OutstandingBalance
FROM Invoice WHERE InvoiceID = 7001;

-- =============================================================================
-- OPTIONAL MUTATION / NEGATIVE TESTS (Uncomment and run one at a time)
-- =============================================================================
-- CALL sp_book_appointment(1002, 1, 101, '2027-01-15 11:00:00', 'Routine follow-up', 'A13', @booking_message);
-- SELECT @booking_message;
--
-- CALL sp_record_invoice_payment(8002, 7001, 500.00, 'UPI', @payment_message);
-- SELECT @payment_message;
--
-- -- Should fail (duplicate consultation):
-- INSERT INTO Consultation VALUES (2002, 1001, 'x', 'y', NULL, NOW());
-- -- Should fail (duplicate composite PK):
-- INSERT INTO TestOrderItem VALUES (4001, 1, 301, 850, 'Ordered', 'Pending');
-- -- Should fail (negative payment):
-- INSERT INTO Payment VALUES (8003, 7001, -10, 'Cash', NOW(), 'Successful');
-- -- Should fail (trigger double-booking):
-- INSERT INTO Appointment VALUES (1099, 1, 101, '2026-11-20 10:00:00', 'Duplicate slot', NOW(), 'TEST', 'Booked');
-- -- Should fail (trigger overpayment once paid):
-- INSERT INTO Payment VALUES (8999, 7001, 1.00, 'Cash', NOW(), 'Successful');
