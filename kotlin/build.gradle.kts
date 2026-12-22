plugins {
    kotlin("jvm") version "2.5.0"
    application
    jacoco
}

repositories { mavenCentral() }

dependencies { testImplementation(kotlin("test")) }

kotlin { compilerOptions { allWarningsAsErrors = true } }

application { mainClass = "payroll.MainKt" }

tasks.test {
    useJUnitPlatform()
    inputs.dir("../testdata/cases")
    finalizedBy(tasks.jacocoTestReport)
}

tasks.jacocoTestReport { reports { csv.required = true } }
